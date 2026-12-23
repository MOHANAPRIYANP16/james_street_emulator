"""Two-pass assembler, integer fields are unsigned."""
from pathlib import Path
import sys

names = "NOP SET_OUT SET_OE SET_OD WAIT MOVI SHOUT SHIN SAMPLE DJNZ JMP BR_PIN WAIT_PIN OUTREG HALT TRAP".split()
layouts = ["","mb","mb","mb","t","rb","rpd","rpd","r","ra","a","rva","rvt","rb","","c"]
fields = dict(m=(8,8), b=(0,8), t=(0,24), r=(25,3), p=(22,3),
              d=(21,1), a=(0,6), v=(24,1), c=(0,7))

def assemble(source):
    labels, lines = {}, []
    for line in source.upper().splitlines():
        line = line.split("#")[0].strip()
        if ":" in line:
            label,line = line.split(":",1)
            if not label.isidentifier() or label in labels:
                raise ValueError(label)
            labels[label] = len(lines)
        if line.strip():
            lines.append(line.replace(","," ").split())
    if not 1 <= len(lines) <= 64:
        raise ValueError("expected 1..64 instructions")
    words = []
    for name,*args in lines:
        op = names.index(name)
        word = op << 28
        for key,arg in zip(layouts[op],args,strict=True):
            offset,bits = fields[key]
            if key == "a" and arg in labels:
                value = labels[arg]
            else:
                value = int(arg,0)
            if not (int(key=="t") <= value < 1 << bits):
                raise ValueError((name,arg))
            word |= value << offset
        words.append(word)
    return words

def build(path):
    words = assemble(path.read_text())
    path.with_suffix(".hex").write_text("".join(f"{w:08x}\n" for w in words))
    path.with_suffix(".bin").write_bytes(b"".join(w.to_bytes(4,"big") for w in words))
    return words

if __name__ == "__main__":
    for arg in sys.argv[1:]:
        print(arg,len(build(Path(arg))))
