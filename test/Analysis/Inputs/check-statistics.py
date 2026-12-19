import json
import sys

with open(sys.argv[1]) as f:
    report = json.load(f)
with open(sys.argv[2]) as f:
    expected = json.load(f)

keys = [
    "instruction_count", "basic_block_count", "alu_count", "special_math_count",
    "memory_count", "memory_read_count", "memory_write_count",
    "texture_sampling_count", "coordination_count",
]
functions = report.pop("functions")
assert [f["name"] for f in functions] == list(expected)
total = dict.fromkeys(keys, 0)
for function in functions:
    name = function.pop("name")
    counts = dict.fromkeys(keys, 0)
    counts.update(expected[name])
    assert function == counts, (name, function, counts)
    for key in keys:
        total[key] += counts[key]
assert report == total, (report, total)
