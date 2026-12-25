class_name ShadowLink
extends Node
## Receives the shadow mask that TouchDesigner sends over UDP.
##
## Packet format: 1,800 bytes = 160 x 90 bits, row by row from the top-left,
## most significant bit first (numpy.packbits). A 1 bit means "shadow here".
## The mask is stored in `image` (RGBA8, alpha 255 = shadow) so the rest of the
## game can combine and convert it with fast built-in Image/BitMap calls.

signal mask_updated

const W := 160
const H := 90
const PACKET_SIZE := 1800

@export var port := 9001

## The latest mask. White pixels; alpha 255 = shadow, alpha 0 = lit wall.
var image: Image
## True while packets are arriving (one in the last second).
var connected := false
## Total packets accepted, handy for debugging.
var packets := 0

var _udp := PacketPeerUDP.new()
var _last_packet := PackedByteArray()
var _last_rx_ms := -100000
var _lut: Array[PackedByteArray] = []


func _ready() -> void:
	image = Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	_build_lut()
	var err := _udp.bind(port, "127.0.0.1")
	if err != OK:
		push_error("ShadowLink: could not listen on UDP port %d (error %d). Is another copy of the game running?" % [port, err])


func _process(_delta: float) -> void:
	# Drain the socket and keep only the newest packet: old frames are useless.
	var latest := PackedByteArray()
	while _udp.get_available_packet_count() > 0:
		latest = _udp.get_packet()
	if latest.size() == PACKET_SIZE:
		_last_rx_ms = Time.get_ticks_msec()
		packets += 1
		if latest != _last_packet:
			_last_packet = latest
			_unpack(latest)
			mask_updated.emit()
	elif latest.size() > 0:
		push_warning("ShadowLink: got a %d-byte packet, expected %d. Check the TouchDesigner resolution (160x90)." % [latest.size(), PACKET_SIZE])
	connected = Time.get_ticks_msec() - _last_rx_ms < 1000


func _unpack(data: PackedByteArray) -> void:
	# One lookup per byte (8 pixels) keeps this fast in GDScript.
	var out := PackedByteArray()
	for b in data:
		out.append_array(_lut[b])
	image.set_data(W, H, false, Image.FORMAT_RGBA8, out)


func _build_lut() -> void:
	# For every possible byte, the 8 RGBA pixels it stands for.
	for v in 256:
		var chunk := PackedByteArray()
		chunk.resize(32)
		for bit in 8:
			var on := ((v >> (7 - bit)) & 1) == 1
			chunk[bit * 4] = 255
			chunk[bit * 4 + 1] = 255
			chunk[bit * 4 + 2] = 255
			chunk[bit * 4 + 3] = 255 if on else 0
		_lut.append(chunk)
