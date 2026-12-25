# Shadow Snapshot: builds the whole TouchDesigner network in one go.
# Open shadow_snapshot.toe, then run this from the Textport (Dialogs > Textport and DATs):
#   exec(open(project.folder + '/build_network.py').read())
# Safe to run again: it rebuilds the nodes it owns and leaves everything else alone.

SENDER_CODE = r'''# Shadow Snapshot sender: runs every frame (Frame End).
# Reads the 160x90 straightened camera image from mask_src, decides which
# cells are shadow, and sends them to Godot as 1,800 bytes over UDP.
import socket
import numpy as np

SOURCE = 'mask_src'
HOST, PORT = '127.0.0.1', 9001
W, H = 160, 90
RATIO = 0.55          # darker than 55% of the lit wall = shadow
HYSTERESIS = 0.06     # edge cells keep their last state, so edges don't flicker
FLIP_VERTICAL = True  # set False if the game's shadows come out upside down

_sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
_prev = None

def onFrameEnd(frame):
    global _prev
    img = op(SOURCE).numpyArray()
    if img is None or img.shape[0] != H or img.shape[1] != W:
        return
    if FLIP_VERTICAL:
        img = img[::-1]
    v = img[:, :, :3].max(axis=2)
    ref = float(np.percentile(v, 95)) + 1e-6
    if _prev is None:
        solid = v < ref * RATIO
    else:
        dark = v < ref * (RATIO - HYSTERESIS)
        light = v > ref * (RATIO + HYSTERESIS)
        solid = np.where(dark, True, np.where(light, False, _prev))
    _prev = solid
    _sock.sendto(np.packbits(solid.astype(np.uint8)).tobytes(), (HOST, PORT))
    return
'''

def _set(o, name, value):
    try:
        setattr(o.par, name, value)
    except Exception as e:
        print('  could not set %s.%s: %s' % (o.name, name, e))

def build():
    root = op('/project1')
    names = ['videodevin1', 'cornerpin1', 'resolution1', 'mask_src', 'shadow_sender']
    for n in names:
        old = root.op(n)
        if old is not None:
            old.destroy()

    x0, y0 = 0, -600
    cam = root.create(videodeviceinTOP, 'videodevin1')
    pin = root.create(cornerpinTOP, 'cornerpin1')
    res = root.create(resolutionTOP, 'resolution1')
    out = root.create(nullTOP, 'mask_src')
    exe = root.create(executeDAT, 'shadow_sender')
    for i, o in enumerate([cam, pin, res, out]):
        o.nodeX, o.nodeY = x0 + i * 200, y0
    exe.nodeX, exe.nodeY = x0 + 600, y0 - 200

    pin.inputConnectors[0].connect(cam)
    res.inputConnectors[0].connect(pin)
    out.inputConnectors[0].connect(res)

    # Webcam: pick the Logitech if it's listed.
    p = cam.par.device
    labels, names_ = list(p.menuLabels), list(p.menuNames)
    print('Cameras found:', labels)
    for lab, nm in zip(labels, names_):
        if any(k in lab.lower() for k in ('c920', 'logitech', 'hd pro')):
            p.val = nm
            break
    print('Using camera:', p.menuLabels[p.menuIndex] if labels else '(none)')

    _set(pin, 'outputresolution', 'custom')
    _set(pin, 'resolutionw', 640)
    _set(pin, 'resolutionh', 360)
    _set(res, 'outputresolution', 'custom')
    _set(res, 'resolutionw', 160)
    _set(res, 'resolutionh', 90)
    _set(res, 'inputfiltertype', 'mipmap')

    exe.text = SENDER_CODE
    _set(exe, 'active', True)
    _set(exe, 'frameend', True)

    try:
        out.current = True
    except Exception:
        pass
    print('Shadow Snapshot network built: videodevin1 -> cornerpin1 -> resolution1 -> mask_src, plus shadow_sender.')
    print('mask_src resolution:', out.width, 'x', out.height)

build()

try:
    project.save(project.folder + '/shadow_snapshot.toe')
    print('Saved to', project.folder + '/shadow_snapshot.toe')
except Exception as e:
    print('Could not save automatically, press Cmd+S:', e)
