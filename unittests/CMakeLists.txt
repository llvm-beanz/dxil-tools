set(LLVM_LINK_COMPONENTS Support)

add_custom_target(DXILUnitTests)
set_target_properties(DXILUnitTests PROPERTIES FOLDER "LLVM/Tests")

add_unittest(DXILUnitTests DXILTests
  AsmParserTest.cpp
  AttributeImplTest.cpp
  BitcodeHeaderTest.cpp
  BitcodeTest.cpp
  ConstantsContextTest.cpp
  IRHeadersTest.cpp
  IRTest.cpp
  IntrinsicsTest.cpp
  PatternMatchTest.cpp
  UseTest.cpp

  DEPENDS
  dxil_intrinsics_gen
  intrinsics_gen
  )

target_link_libraries(DXILTests PRIVATE DXILAsmParser DXILBitReader DXILBitWriter DXILCore)

configure_lit_site_cfg(
  ${CMAKE_CURRENT_SOURCE_DIR}/lit.site.cfg.py.in
  ${CMAKE_CURRENT_BINARY_DIR}/lit.site.cfg.py
  MAIN_CONFIG ${CMAKE_CURRENT_SOURCE_DIR}/lit.cfg.py
  )

add_lit_testsuite(check-dxil-tools-unit "Running DXIL tools unit tests"
  ${CMAKE_CURRENT_BINARY_DIR}
  EXCLUDE_FROM_CHECK_ALL
  DEPENDS DXILUnitTests
  )
