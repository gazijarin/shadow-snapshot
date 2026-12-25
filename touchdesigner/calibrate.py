# Shadow Snapshot: automatic calibration.
# 1. In the game press Start (or C): the wall shows a black calibration screen
#    with four white squares.
# 2. In TouchDesigner open Dialogs > Textport and DATs and run:
#      exec(open(project.folder + '/calibrate.py').read())
# 3. Press Start in the game again.
#
# It finds the four white markers in the webcam image, works out the
# perspective from them, and sets the Corner Pin's Extract corners to where the
# picture's corners are, even if the bottom of the picture is hidden behind
# things on the table. (If it sees the older white calibration screen instead,
# it falls back to fitting the picture's edges.)
import numpy as np
from collections import deque

GAME_W, GAME_H = 1920.0, 1080.0
# Marker centres in game pixels (must match CAL_MARKERS in scripts/main.gd):
MARKERS = [(180, 150), (1740, 150), (180, 690), (1740, 690)]   # tl, tr, ml, mr


def _blobs(m):
    """Connected bright regions: list of dicts with count, centre and bounding box."""
    H, W = m.shape
    seen = np.zeros_like(m, bool)
    out = []
    for y0, x0 in zip(*np.nonzero(m)):
        if seen[y0, x0]:
            continue
        q = deque([(y0, x0)]); seen[y0, x0] = True
        n = 0; sy = 0.0; sx = 0.0
        ymin = ymax = y0; xmin = xmax = x0
        while q:
            y, x = q.popleft(); n += 1; sy += y; sx += x
            ymin = min(ymin, y); ymax = max(ymax, y); xmin = min(xmin, x); xmax = max(xmax, x)
            for yy, xx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
                if 0 <= yy < H and 0 <= xx < W and m[yy, xx] and not seen[yy, xx]:
                    seen[yy, xx] = True; q.append((yy, xx))
        out.append({'n': n, 'y': sy / n, 'x': sx / n, 'box': (ymin, xmin, ymax, xmax),
                    'edge': ymin == 0 or xmin == 0 or ymax == H - 1 or xmax == W - 1})
    return out


def _pick_markers(blobs, h, w):
    """The four blobs that look most like the markers: square-ish, not touching
    the frame, not huge, and as close to the same size as possible."""
    from itertools import combinations
    cands = []
    for b in blobs:
        y0, x0, y1, x1 = b['box']
        bh, bw = y1 - y0 + 1, x1 - x0 + 1
        fill = b['n'] / float(bh * bw)
        if b['edge'] or b['n'] < 12 or b['n'] > 0.03 * h * w:
            continue
        if fill < 0.5 or not (0.4 <= bw / float(bh) <= 2.5):
            continue
        cands.append(b)
    cands.sort(key=lambda b: -b['n'])
    cands = cands[:10]
    best, best_ratio = None, 1e9
    for four in combinations(cands, 4):
        sizes = [b['n'] for b in four]
        ratio = max(sizes) / float(min(sizes))
        if ratio < best_ratio:
            best, best_ratio = four, ratio
    return best, best_ratio


def _homography(src, dst):
    """3x3 H with dst ~ H * src, from 4+ point pairs (DLT)."""
    A = []
    for (x, y), (u, v) in zip(src, dst):
        A.append([-x, -y, -1, 0, 0, 0, u * x, u * y, u])
        A.append([0, 0, 0, -x, -y, -1, v * x, v * y, v])
    _, _, vt = np.linalg.svd(np.asarray(A, float))
    Hm = vt[-1].reshape(3, 3)
    return Hm / Hm[2, 2]


def _apply(Hm, x, y):
    p = Hm @ np.array([x, y, 1.0])
    return p[0] / p[2], p[1] / p[2]


def find_corners_markers(img):
    """img: H x W x 3+ floats, row 0 = BOTTOM (TouchDesigner order).
    Returns ({corner: (fx, fy)}, info) with fractions, y measured from the bottom."""
    H, W = img.shape[:2]
    k = 2
    small = img[: H // k * k, : W // k * k, :3].reshape(H // k, k, W // k, k, 3).mean(axis=(1, 3))
    white = small.min(axis=2)
    lo, hi = np.percentile(white, 50), np.percentile(white, 99.9)
    if hi - lo < 0.15:
        raise RuntimeError('No bright markers found. Is the calibration screen on the wall?')
    h, w = white.shape
    four, ratio = _pick_markers(_blobs(white > lo + 0.5 * (hi - lo)), h, w)
    if four is None:
        raise RuntimeError('Could not find four square white markers. Is the black calibration screen '
                           'on the wall, with all four squares in the webcam view?')
    if ratio > 4.0:
        raise RuntimeError('The four square spots found are very different in size, so they are '
                           'probably not the markers.')
    pts = [((b['x'] + 0.5) / w, (b['y'] + 0.5) / h) for b in four]   # fractions, y from bottom
    # sort: the two highest are the top markers (larger y), then left/right by x
    pts.sort(key=lambda p: -p[1])
    top = sorted(pts[:2]); mid = sorted(pts[2:])
    cam = [top[0], top[1], mid[0], mid[1]]
    game = [(x / GAME_W, 1.0 - y / GAME_H) for x, y in MARKERS]
    Hm = _homography(game, cam)
    corners = {'tl': _apply(Hm, 0, 1), 'tr': _apply(Hm, 1, 1), 'bl': _apply(Hm, 0, 0), 'br': _apply(Hm, 1, 0)}
    return corners, {'markers found': 4, 'marker size spread': round(ratio, 2)}


# --- Fallback: the older white calibration screen (fit the picture's edges) ---

def _ransac_line(t, s, tol=1.5, tries=600):
    """Line s = a*t + b through the largest set of collinear points."""
    t = np.asarray(t, float); s = np.asarray(s, float)
    rng = np.random.default_rng(1)
    best, best_keep = -1, None
    n = len(t)
    for _ in range(tries):
        i, j = rng.integers(0, n, 2)
        if abs(t[i] - t[j]) < n * 0.15:
            continue
        a = (s[j] - s[i]) / (t[j] - t[i])
        b = s[i] - a * t[i]
        keep = np.abs(s - (a * t + b)) < tol
        if keep.sum() > best:
            best, best_keep = keep.sum(), keep
    a, b = np.polyfit(t[best_keep], s[best_keep], 1)
    return a, b, best / n

def _largest_blob(m):
    H, W = m.shape
    seen = np.zeros_like(m, bool)
    best = None; best_n = 0
    for y0, x0 in zip(*np.nonzero(m)):
        if seen[y0, x0]:
            continue
        q = deque([(y0, x0)]); seen[y0, x0] = True; pts = []
        while q:
            y, x = q.popleft(); pts.append((y, x))
            for yy, xx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
                if 0 <= yy < H and 0 <= xx < W and m[yy, xx] and not seen[yy, xx]:
                    seen[yy, xx] = True; q.append((yy, xx))
        if len(pts) > best_n:
            best_n, best = len(pts), pts
    out = np.zeros_like(m, bool)
    if best:
        ys, xs = zip(*best); out[list(ys), list(xs)] = True
    return out

def find_corners_edges(img):
    """img: H x W x 3+ floats, row 0 = BOTTOM of the image (TouchDesigner order)."""
    H, W = img.shape[:2]
    k = 2
    small = img[: H // k * k, : W // k * k, :3].reshape(H // k, k, W // k, k, 3).mean(axis=(1, 3))
    white = small.min(axis=2)              # white light is bright in all three channels
    lo, hi = np.percentile(white, 5), np.percentile(white, 99.5)
    # Two masks: a strict one for the top and bottom edges (so a lit table or
    # objects below the picture don't count), and a loose "any light at all"
    # one for the sides, where the picture can fall off onto a dimmer surface.
    m = _largest_blob(white > lo + 0.45 * (hi - lo))
    loose = _largest_blob(white > lo + 0.12 * (hi - lo))
    h, w = m.shape
    cut = [name for name, edge in (('top', m[-1, :]), ('bottom', m[0, :]), ('left', m[:, 0]), ('right', m[:, -1]))
           if edge.mean() > 0.03]
    if cut:
        raise RuntimeError('The picture runs off the %s of the webcam view. Aim the webcam so there is '
                           'dark wall all around the picture, then run this again.' % ' and '.join(cut))
    ys, xs = np.nonzero(m)
    if len(xs) < 0.03 * h * w:
        raise RuntimeError('Not enough white area. Is the calibration screen on the wall?')
    x0, x1 = np.percentile(xs, [0.5, 99.5]); y0, y1 = np.percentile(ys, [0.5, 99.5])
    cw, ch = x1 - x0, y1 - y0
    top, bot, lef, rig = [], [], [], []
    for x in range(int(x0 + 0.05 * cw), int(x1 - 0.05 * cw)):
        col = m[:, x]
        if col.any():
            bot.append((x, int(np.argmax(col))))
            top.append((x, h - 1 - int(np.argmax(col[::-1]))))
    for y in range(int(y0 + 0.08 * ch), int(y1 - 0.08 * ch)):
        row = loose[y, :]
        if row.any():
            lef.append((y, int(np.argmax(row))))
            rig.append((y, w - 1 - int(np.argmax(row[::-1]))))
    lines, agree = {}, {}
    for name, pts in (('top', top), ('bottom', bot), ('left', lef), ('right', rig)):
        if len(pts) < 10:
            raise RuntimeError('Could not see the %s edge of the picture.' % name)
        a, b, frac = _ransac_line(*zip(*pts))
        lines[name], agree[name] = (a, b), frac

    def meet(hz, vt):
        (ha, hb), (va, vb) = lines[hz], lines[vt]
        x = (va * hb + vb) / (1 - va * ha)
        return x, ha * x + hb
    corners = {'tl': meet('top', 'left'), 'tr': meet('top', 'right'),
               'bl': meet('bottom', 'left'), 'br': meet('bottom', 'right')}

    # The bottom edge is often hidden behind objects on the table. The
    # calibration screen has a black square in each corner, so follow each side
    # edge down until it steps in by the square's width; the square's lower
    # edge is the picture's real bottom corner.
    thr = lo + 0.12 * (hi - lo)

    def lit(y, x):
        yi, xi = int(round(y)), int(round(x))
        return 0 <= yi < h and 0 <= xi < w and white[yi, xi] > thr

    def bottom_corner(side_name, inward, top_corner):
        a, b = lines[side_name]
        xat = lambda y: a * y + b
        ym = (y0 + y1) / 2.0
        y = ym
        while y < h - 1 and lit(y, xat(y) + inward * 2):
            y += 1
        size = top_corner[1] - y            # height of the top square on this side
        if not (1.5 <= size <= 0.2 * ch):
            return None
        y = ym
        while y > 0 and lit(y, xat(y) + inward * 2):
            y -= 1
        start = y
        while y > 0 and not lit(y, xat(y) + inward * 2) and lit(y, xat(y) + inward * 1.6 * size):
            y -= 1
        rows = start - y
        if not (0.4 * size <= rows <= 2.5 * size):
            return None
        return (xat(y + 0.5), y + 0.5)

    found = {}
    for name, side, inward, top in (('bl', 'left', 1.0, 'tl'), ('br', 'right', -1.0, 'tr')):
        c = bottom_corner(side, inward, corners[top])
        if c is not None:
            found[name] = c
    corners.update(found)
    agree['bottom corners from squares'] = len(found) / 2.0
    # each small pixel is k camera pixels; +0.5 for pixel centres
    frac = {c: ((x + 0.5) / w, (y + 0.5) / h) for c, (x, y) in corners.items()}
    return frac, agree

def calibrate(apply=True):
    cam = op('/project1/videodevin1')
    cp = op('/project1/cornerpin1')
    img = cam.numpyArray()
    try:
        frac, info = find_corners_markers(img)
        print('Found the four white markers.')
    except RuntimeError as e1:
        try:
            frac, info = find_corners_edges(img)
            print('No markers (%s) Fitting the edges of a white screen instead.' % e1)
        except RuntimeError as e2:
            print('Could not calibrate.', e1, e2)
            return None
    bad = False
    for c in ('tl', 'tr', 'bl', 'br'):
        fx, fy = frac[c]
        out = not (-0.05 <= fx <= 1.05 and -0.05 <= fy <= 1.05)
        bad |= out
        print('  %s corner: x %.3f, y %.3f%s' % (c, fx, fy, '   <-- outside the camera view!' if out else ''))
    if bad:
        print('Not applied: part of the picture is outside the webcam view. Aim the webcam so the whole picture fits.')
        return frac
    if not apply:
        return frac
    for c in ('tl', 'tr', 'bl', 'br'):
        setattr(cp.par, 'extract%sx' % c, round(float(frac[c][0]), 4))
        setattr(cp.par, 'extract%sy' % c, round(float(frac[c][1]), 4))
    cp.par.extractmapping = 'perspective'
    print('Calibration applied. Press Start in the game, then save TouchDesigner (File > Save).')
    return frac

calibrate()
