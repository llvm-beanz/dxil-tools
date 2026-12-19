import os
import shutil

import lit.formats
from lit.llvm import llvm_config

config.name = "DXIL tools"
config.test_format = lit.formats.ShTest()
config.suffixes = [".ll", ".td", ".spvasm"]
config.test_source_root = os.path.dirname(__file__)
config.test_exec_root = config.dxil_test_exec_root

llvm_config.use_default_substitutions()
llvm_config.with_environment("PATH", config.llvm_tools_dir, append_path=True)
llvm_config.add_tool_substitutions(
    ["dxil-analyze", "dxil-as", "dxil-dis", "dxil-tblgen", "llvm-bcanalyzer", "llvm-objdump",
     "obj2yaml", "split-file", "FileCheck"],
    [config.llvm_tools_dir],
)
config.substitutions.append(("%dxil_include", config.dxil_include_dir))

if all(shutil.which(tool, path=config.environment["PATH"])
       for tool in ("spirv-as", "spirv-dis")):
    config.available_features.add("spirv-tools")
