package com.example.ai_scribe_copilot

import android.media.AudioManager
import android.content.Context
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val AUDIO_GAIN_CHANNEL = "audio_gain"
    
    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AUDIO_GAIN_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "setInputGain" -> {
                    val gain = call.argument<Double>("gain") ?: 1.0
                    val success = setMicrophoneGain(gain)
                    if (success) {
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
                "getInputGain" -> {
                    val gain = getMicrophoneGain()
                    result.success(gain)
                }
                "getMaxInputGain" -> {
                    result.success(2.0) // Max gain is 200%
                }
                "getMinInputGain" -> {
                    result.success(0.0) // Min gain is 0%
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }
    
    private fun setMicrophoneGain(gain: Double): Boolean {
        return try {
            val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            
            // Calculate stream volume based on gain (0.0 to 2.0)
            // Note: Android doesn't have direct microphone gain control via AudioManager
            // We use the mic sensitivity adjustment through volume control as an approximation
            val maxVolume = audioManager.getStreamMaxVolume(AudioManager.STREAM_VOICE_CALL)
            val targetVolume = (gain * maxVolume / 2.0).toInt().coerceIn(0, maxVolume)
            
            // Set the microphone-related stream volume
            audioManager.setStreamVolume(
                AudioManager.STREAM_VOICE_CALL,
                targetVolume,
                0 // No flags - silent change
            )
            
            // Store the gain value for retrieval
            getSharedPreferences("audio_settings", Context.MODE_PRIVATE)
                .edit()
                .putFloat("mic_gain", gain.toFloat())
                .apply()
            
            true
        } catch (e: Exception) {
            e.printStackTrace()
            false
        }
    }
    
    private fun getMicrophoneGain(): Double {
        return try {
            // Retrieve stored gain value
            getSharedPreferences("audio_settings", Context.MODE_PRIVATE)
                .getFloat("mic_gain", 1.0f)
                .toDouble()
        } catch (e: Exception) {
            1.0 // Default gain
        }
    }
}
