"""Check the proof slice preserves the sole RTL victim-address assignment."""
from pathlib import Path
import re

rtl = Path("rtl/l2/SharedL2DirectoryArray.sv").read_text()
top = Path("rtl/top/CoherentCacheSubsystem.sv").read_text()
proof = Path(__file__).with_name("l2_victim_address_slice.sv").read_text()
assert "parameter int L2_SETS = 512" in top
assert ".SETS(L2_SETS), .WAYS(8), .TAG_WIDTH(26 - $clog2(L2_SETS))" in top
assert "input logic [16:0] selected_tag" in proof
assert "input logic [8:0] alloc_set" in proof
rtl_assignment, = re.findall(r"\balloc_victim_addr\s*=\s*(.*?);", rtl, re.DOTALL)
proof_assignment, = re.findall(r"\balloc_victim_addr\s*=\s*(.*?);", proof, re.DOTALL)
array_read = "tag_array[alloc_set][replacement_ptr[alloc_set]]"
assert rtl_assignment.count(array_read) == 1
def normalize(text: str) -> str:
    return "".join(text.split())
assert normalize(rtl_assignment.replace(array_read, "selected_tag")) == normalize(proof_assignment)
