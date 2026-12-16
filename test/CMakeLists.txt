configure_lit_site_cfg(
  ${CMAKE_CURRENT_SOURCE_DIR}/lit.site.cfg.py.in
  ${CMAKE_CURRENT_BINARY_DIR}/lit.site.cfg.py
  MAIN_CONFIG ${CMAKE_CURRENT_SOURCE_DIR}/lit.cfg.py
  )

add_lit_testsuite(check-dxil-tools "Running DXIL tools tests"
  ${CMAKE_CURRENT_BINARY_DIR}
  ${DXIL_TOOLS_BINARY_DIR}/unittests
  DEPENDS dxil-analyze dxil-as dxil-dis dxil-tblgen llvm-bcanalyzer llvm-objdump obj2yaml
          split-file FileCheck DXILUnitTests
  )
