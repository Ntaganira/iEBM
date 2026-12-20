//
//  Generated file. Do not edit.
//

// clang-format off

#include "generated_plugin_registrant.h"

#include <flutter_ocr_native/flutter_ocr_native_plugin.h>
#include <mobile_scanner/mobile_scanner_plugin_c_api.h>

void RegisterPlugins(flutter::PluginRegistry* registry) {
  FlutterOcrNativePluginRegisterWithRegistrar(
      registry->GetRegistrarForPlugin("FlutterOcrNativePlugin"));
  MobileScannerPluginCApiRegisterWithRegistrar(
      registry->GetRegistrarForPlugin("MobileScannerPluginCApi"));
}
