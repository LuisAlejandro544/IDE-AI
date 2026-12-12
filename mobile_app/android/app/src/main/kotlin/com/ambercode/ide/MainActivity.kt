// Actividad principal de Android para AmberCode IDE.
// Expone un MethodChannel ligero (`com.ambercode.ide/runtime`) para informar a Rust y Flutter
// las rutas seguras del sistema (`nativeLibraryDir` para ejecutar `libproot.so` bajo W^X,
// `filesDir` para extraer el rootfs Alpine Linux y la arquitectura real 32/64 bits del proceso).
package com.ambercode.ide

import android.os.Build
import android.os.Process
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val RUNTIME_CHANNEL = "com.ambercode.ide/runtime"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, RUNTIME_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getRuntimeInfo" -> {
                        val nativeLibDir = applicationInfo.nativeLibraryDir ?: ""
                        val filesDirPath = filesDir.absolutePath
                        val prootBin = File(nativeLibDir, "libproot.so")
                        val loaderBin = File(nativeLibDir, "libproot_loader.so")
                        val tallocBin = File(nativeLibDir, "libtalloc.so")
                        val shmemBin = File(nativeLibDir, "libandroid-shmem.so")
                        val info = mapOf(
                            "nativeLibraryDir" to nativeLibDir,
                            "filesDir" to filesDirPath,
                            "is64Bit" to Process.is64Bit(),
                            "supportedAbis" to Build.SUPPORTED_ABIS.toList(),
                            "hasProotBinary" to (
                                prootBin.exists() &&
                                    loaderBin.exists() &&
                                    tallocBin.exists() &&
                                    shmemBin.exists()
                                )
                        )
                        result.success(info)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
