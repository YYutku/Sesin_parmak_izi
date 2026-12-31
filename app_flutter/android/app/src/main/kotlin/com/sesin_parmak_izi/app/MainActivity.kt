package com.sesin_parmak_izi.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun provideFlutterEngine(context: android.content.Context): FlutterEngine =
        (application as ProtectionApp).getOrCreateEngine()

    override fun shouldDestroyEngineWithHost(): Boolean = false
}
