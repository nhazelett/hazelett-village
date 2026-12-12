"""Packed, single-buffer glTF 2.0 files used by the studio."""
import json
import struct

import numpy as np


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


class Glb:
    def __init__(self, path):
        self.path = path
        data = path.read_bytes()
        require(len(data) >= 28, "Truncated GLB")
        magic, version, size, n, kind = struct.unpack_from("<4sIII4s", data)
        require((magic, version, size, kind) == (b"glTF", 2, len(data), b"JSON")
                and n <= size - 28, "Invalid GLB 2.0 header")
        self.doc = json.loads(data[20:20 + n])
        binary, tag = struct.unpack_from("<I4s", data, n + 20)
        require(tag == b"BIN\0" and binary == len(data) - 28 - n, "Invalid GLB binary chunk")
        self.buffer = memoryview(data)[28 + n:]
        buffers = self.doc["buffers"]
        require(len(buffers) == 1 and 0 <= binary - buffers[0]["byteLength"] <= 3,
                "Expected one embedded buffer")
        for item in buffers + self.doc.get("images", []):
            require("uri" not in item, "External buffers and images are unsupported")
        for view in self.doc["bufferViews"]:
            start = view.get("byteOffset", 0)
            require(view["buffer"] == 0 and 0 <= start < start + view["byteLength"] <= binary,
                    "Buffer view out of bounds")
        for image in self.doc.get("images", []):
            require(0 <= image["bufferView"] < len(self.doc["bufferViews"])
                    and image["mimeType"] in ("image/jpeg", "image/png"),
                    "Expected embedded JPEG or PNG textures")
        require(not self.doc.get("extensionsRequired"), "Export uncompressed, standard glTF")

    def image(self, index):
        view = self.doc["bufferViews"][self.doc["images"][index]["bufferView"]]
        start = view.get("byteOffset", 0)
        return self.buffer[start:start + view["byteLength"]]

    def array(self, index):
        require(0 <= index < len(self.doc["accessors"]), "Invalid accessor")
        acc = self.doc["accessors"][index]
        require(0 <= acc["bufferView"] < len(self.doc["bufferViews"]), "Invalid buffer view")
        view = self.doc["bufferViews"][acc["bufferView"]]
        width = {"VEC2": 2, "VEC3": 3, "VEC4": 4, "SCALAR": 1, "MAT4": 16}[acc["type"]]
        dtype = np.dtype({5126: "<f", 5125: "<I", 5123: "<H", 5121: "B"}[acc["componentType"]])
        count = acc["count"]
        start = acc.get("byteOffset", 0)
        stride = view.get("byteStride", dtype.itemsize * width)
        require("sparse" not in acc and not acc.get("normalized") and count > 0
                and stride >= dtype.itemsize * width and start >= 0
                and start + (count - 1) * stride + dtype.itemsize * width <= view["byteLength"],
                "Unsupported or out-of-bounds accessor")
        return np.ndarray((count, width), dtype, buffer=self.buffer,
                          offset=view.get("byteOffset", 0) + start, strides=(stride, dtype.itemsize))


def encode(doc, data):
    raw = json.dumps(doc, separators=(",", ":"), allow_nan=False).encode()
    raw += b" " * (-len(raw) % 4)
    header = struct.pack("<4sIII4s", b"glTF", 2, len(raw) + len(data) + 28, len(raw), b"JSON")
    return header + raw + struct.pack("<I4s", len(data), b"BIN\0") + data


def clean_image(payload):
    """Remove leading APP1/APP2 metadata without altering the JPEG image stream."""
    data = bytes(payload)
    if not data.startswith(b"\xff\xd8"):
        return data
    cursor = 2
    out = bytearray(data[:cursor])
    while data[cursor:cursor+2] in (b"\xff\xe0", b"\xff\xe1", b"\xff\xe2"):
        length = int.from_bytes(data[cursor+2:cursor+4], "big")
        end = cursor + 2 + length
        require(length >= 2 and end <= len(data), "Broken JPEG metadata")
        if data[cursor+1] == 0xe0:
            out.extend(data[cursor:end])
        cursor = end
    return bytes(out) + data[cursor:]
