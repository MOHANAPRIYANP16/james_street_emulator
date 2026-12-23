"""Optional lockstep check against the private pre-refactor archive."""
import hashlib
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile

root = Path(__file__).resolve().parents[1]
archive = Path(sys.argv[1]) if len(sys.argv)>1 else root/"James_street.zip"
digest = "c97c2ab436599116cb096549bdf1bda8a6537cb053f4fddc69bfeeae018e4bf1"
if hashlib.sha256(archive.read_bytes()).hexdigest()!=digest:
    raise ValueError("Expected the original verified James_street.zip")
comparison = """
 wire [7:0] old_status, old_out, old_oe;
 legacy_top reference(ui,old_status,bus,old_out,old_oe,ena,clk,rst);
 always @(negedge clk) begin
   if({uo,o,e,d.pc,d.code,d.engine.left,d.memory.valid} !==
      {old_status,old_out,old_oe,reference.pc,reference.code,reference.left,reference.valid})
       $fatal(1,"baseline divergence at %t",$time);
 end
 genvar idx;
 generate for(idx=0;idx<8;idx=idx+1) begin : compare_rf
   always @(negedge clk)
     if(d.registers.rf[idx]!==reference.rf[idx]) $fatal(1,"R%0d divergence",idx);
 end endgenerate
"""
with tempfile.TemporaryDirectory() as tmp, zipfile.ZipFile(archive) as old:
    dst=Path(tmp)
    for name in ["src","test","programs","tools"]:
        shutil.copytree(root/name,dst/name)
    for name in ["verify.py","info.yaml"]:
        shutil.copyfile(root/name,dst/name)
    legacy="\n".join(old.read("James_street/src/"+n+".v").decode()
                     for n in ("host_spi","tt_um_mohanapriyan_protocolforge"))
    legacy=legacy.replace("host_spi","legacy_spi").replace("tt_um_mohanapriyan_protocolforge","legacy_top")
    tb=dst/"test/tb.sv"
    tb.write_text(legacy+"\n"+tb.read_text().replace("endmodule",comparison+"endmodule"))
    subprocess.run([sys.executable,"-B","verify.py"],cwd=dst,check=True)
    print("PASS baseline lockstep",digest)
