"""Check an exported kit's actual indexed triangle counts and compare rebuilds."""
import hashlib
import json
import struct
import sys
from pathlib import Path

def manifest(path):
    raw=Path(path).read_bytes()
    magic,version,total=struct.unpack_from("<4sII",raw)
    assert (magic,version,total)==(b"glTF",2,len(raw))
    length,kind=struct.unpack_from("<I4s",raw,12)
    assert kind==b"JSON"
    doc=json.loads(raw[20:20+length])
    binary=memoryview(raw)[28+length:]
    def bytes_for(view):
        info=doc["bufferViews"][view]
        start=info.get("byteOffset",0)
        return binary[start:start+info["byteLength"]]
    assert len(doc["images"])==1 and len(doc["materials"])==2
    result={"palette":hashlib.sha256(bytes_for(doc["images"][0]["bufferView"])).hexdigest()}
    counts={}
    for mesh in doc["meshes"]:
        signature=[]
        tris=0
        for prim in mesh["primitives"]:
            indices=doc["accessors"][prim["indices"]]
            count=indices["count"]
            assert prim.get("mode",4)==4 and count%3==0
            tris+=count//3
            assert "NORMAL" in prim["attributes"] and "TEXCOORD_0" in prim["attributes"]
            # Independent of buffer offsets, serialization whitespace and GLB metadata.
            accessors={**prim["attributes"],"indices":prim["indices"]}
            signature.append((doc["materials"][prim["material"]]["name"],{
                key:hashlib.sha256(bytes_for(doc["accessors"][idx]["bufferView"])).hexdigest()
                for key,idx in accessors.items()}))
        counts[mesh["name"]]=tris
        result[mesh["name"]]=signature
    assert len(counts)==34 and all(0<n<1000 for n in counts.values())
    assemblies={"board and bench":counts["request_board"]+counts["bench"],
                "full stockpile":counts["stockpile"]+9*(counts["supply_log"]+counts["supply_stone"]),
                "lit hearth":counts["campfire"]+5*counts["flame"]+15*12}
    # Each outside corner belongs to two wall sockets. Account for both
    # ends of the most detailed tile, even in a tiny cabin with four elbows.
    for part in ("wall","doorway","window"):
        assemblies[part+" with free ends"]=counts[part]+2*counts["log_free_end"]
        assemblies[part+" between corners"]=counts[part+"_both"]+counts["log_corner"]
        for side in ("left", "right"):
            assemblies[part+" "+side+" corner"]=(counts[part+"_"+side]+counts["log_free_end"]
                                                +counts["log_corner"]//2)
    assert max(assemblies.values())<1000
    print("Highest individual mesh:",max(counts,key=counts.get),max(counts.values()))
    print("Complete props:",assemblies)
    return result

if __name__=="__main__":
    expected=manifest(sys.argv[1])
    if len(sys.argv)>2:
        assert manifest(sys.argv[2])==expected, "Committed GLB differs from the Blender rebuild"
