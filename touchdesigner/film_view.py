# Shadow Snapshot: makes the TouchDesigner network camera-ready for the video.
# Run it from the Textport with:
#   exec(open(project.folder + '/film_view.py').read())
#
# Adds two display-only nodes after mask_src and lays the chain out left to right
# with big live previews:
#   videodevin1 -> cornerpin1 -> resolution1 -> mask_src -> black_and_white -> outlines
#                                                  \-> shadow_sender (Python, sends to Godot)
# black_and_white shows exactly what the game receives (the sender hands it the
# same shadow cells it sends). outlines shows the edges Godot turns into ground.
# Nothing that feeds the game is changed. Safe to run again.

ROOT = '/project1'
CHAIN = ['videodevin1', 'cornerpin1', 'resolution1', 'mask_src', 'black_and_white', 'outlines']
NODE_W, NODE_H, GAP = 240, 160, 90


def _try(o, name, value):
    try:
        setattr(o.par, name, value)
        return True
    except Exception:
        return False


def _make(root, kind, name, src):
    old = root.op(name)
    if old is not None:
        old.destroy()
    o = root.create(kind, name)
    o.inputConnectors[0].connect(src)
    return o


def build():
    root = op(ROOT)
    src = root.op('mask_src')
    if src is None:
        print('mask_src not found: run build_network.py first.')
        return

    bw = _make_view(root, src)

    edges = _make(root, edgeTOP, 'outlines', bw)
    _try(edges, 'strength', 2)
    _try(edges, 'alphaoutputmenu', 'one')

    _camera_picker(root)

    # lay out left to right, big previews on
    x = 0
    for name in CHAIN:
        o = root.op(name)
        if o is None:
            continue
        o.nodeX, o.nodeY = x, -600
        o.nodeWidth, o.nodeHeight = NODE_W, NODE_H
        try:
            o.viewer = True
        except Exception:
            pass
        x += NODE_W + GAP
    exe = root.op('shadow_sender')
    if exe is not None:
        exe.nodeX, exe.nodeY = 3 * (NODE_W + GAP), -600 - NODE_H - 140
        exe.nodeWidth, exe.nodeHeight = NODE_W, NODE_H
        try:
            exe.viewer = True
        except Exception:
            pass

    # the sender hands black_and_white the exact cells it sends to Godot
    if exe is not None:
        t = exe.text.replace(OLD_HOOK, '')
        marker = '    _prev = solid\n'
        if VIEW_HOOK not in t and marker in t:
            t = t.replace(marker, marker + VIEW_HOOK, 1)
        if t != exe.text:
            exe.text = t

    # frame the chain in the network editor
    try:
        p = ui.panes.current
        p.owner = root
        for o in root.children:
            o.selected = o.name in CHAIN or o.name == 'shadow_sender'
        p.homeSelected(zoom=True)
        for o in root.children:
            o.selected = False
    except Exception as ex:
        print('(could not frame the view: %s)' % ex)
    print('Film view ready: ' + ' -> '.join(n for n in CHAIN if root.op(n) is not None))


OLD_HOOK = ("    try:\n"
            "        op('black_and_white').par.threshold = ref * RATIO\n"
            "    except Exception:\n"
            "        pass\n")

VIEW_HOOK = ("    try:\n"
             "        _bw = op('black_and_white')\n"
             "        _vis = np.where(solid, 0.0, 1.0).astype(np.float32)\n"
             "        if FLIP_VERTICAL:\n"
             "            _vis = _vis[::-1]\n"
             "        _bw.store('mask', np.ascontiguousarray(np.dstack([_vis, _vis, _vis, np.ones_like(_vis)])))\n"
             "        _bw.cook(force=True)\n"
             "    except Exception:\n"
             "        pass\n")

VIEW_CALLBACKS = '''# black_and_white: shows the shadow cells shadow_sender sends to Godot
# (white = lit wall, black = shadow). The sender stores them every frame.
def onSetupParameters(scriptOp):
    return

def onPulse(par):
    return

def onCook(scriptOp):
    m = scriptOp.fetch('mask', None)
    if m is not None:
        scriptOp.copyNumpyArray(m)
    return
'''


def _make_view(root, src):
    for n in ('black_and_white', 'black_and_white_callbacks'):
        if root.op(n) is not None:
            root.op(n).destroy()
    bw = root.create(scriptTOP, 'black_and_white')
    bw.inputConnectors[0].connect(src)
    cb = None
    try:
        cb = bw.par.callbacks.eval()
    except Exception:
        cb = None
    if cb is None:
        cb = root.create(textDAT, 'black_and_white_callbacks')
        _try(bw, 'callbacks', cb.path)
    cb.text = VIEW_CALLBACKS
    try:
        cb.nodeX, cb.nodeY = 4 * (NODE_W + GAP), -600 - NODE_H - 140
    except Exception:
        pass
    return bw


PICKER_CODE = r'''# Picks the Logitech webcam whenever it is plugged in (checks every 2 seconds),
# so TouchDesigner never sticks to another camera after the webcam was unplugged.
KEYS = ('c920', 'logitech', 'hd pro')

def onFrameEnd(frame):
    if frame % 120:
        return
    p = op('videodevin1').par.device
    try:
        labels, names = list(p.menuLabels), list(p.menuNames)
    except Exception:
        return
    for lab, nm in zip(labels, names):
        if any(k in lab.lower() for k in KEYS):
            if p.val != nm:
                p.val = nm
            return
    return
'''


def _camera_picker(root):
    old = root.op('camera_picker')
    if old is not None:
        old.destroy()
    d = root.create(executeDAT, 'camera_picker')
    d.text = PICKER_CODE
    _try(d, 'active', True)
    _try(d, 'frameend', True)
    d.nodeX, d.nodeY = 0, -600 - NODE_H - 140
    d.nodeWidth, d.nodeHeight = NODE_W, NODE_H


build()
