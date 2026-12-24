"""Static source wiring guard, not an Android audio hardware test."""
from pathlib import Path
import unittest

HERE = Path(__file__).parent

class FrogMediaPresenceTest(unittest.TestCase):
    def test_only_coarse_foreground_signal(self):
        text = (HERE / 'FrogMediaPresence.kt').read_text()
        self.assertIn('audio.isMusicActive', text)
        self.assertIn('Build.VERSION.SDK_INT >= Build.VERSION_CODES.O', text)
        self.assertIn('audio.activePlaybackConfigurations.any', text)
        self.assertIn('it.audioAttributes.usage == AudioAttributes.USAGE_MEDIA', text)
        self.assertIn('Lifecycle.State.RESUMED', text)
        self.assertIn('!current.hasWindowFocus()', text)
        self.assertLess(text.index('Lifecycle.State.RESUMED'), text.index('getSystemService'))
        self.assertLess(text.index('!current.hasWindowFocus()'), text.index('getSystemService'))
        self.assertIn('FrogMediaSnapshot.unavailable("not_resumed")', text)
        self.assertIn('FrogMediaSnapshot.unavailable("not_focused")', text)
        self.assertIn('result.success(sample.active)', text)
        self.assertIn('result.success(sample.diagnostic())', text)
        for key in ('active', 'streamActive', 'mediaActive', 'reason'):
            self.assertIn(f'"{key}" to', text)
        self.assertIn('catch (_: Exception)', text)
        for forbidden in ('MediaSessionManager', 'getClientUid', 'getClientPid', 'getPlayerInterfaceId',
                          'getAudioSessionId', 'getAudioDeviceInfo', 'clientUid', 'clientPid',
                          'playerInterfaceId', 'audioSessionId', 'audioDeviceInfo',
                          'AudioRecord', 'NotificationListenerService', 'requestPermissions(',
                          'registerAudioPlaybackCallback', 'getInstalledPackages(',
                          'requestAudioFocus(', 'Log.', 'getSharedPreferences('):
            self.assertNotIn(forbidden, text)

    def test_overlay_registration_and_no_extra_permissions(self):
        activity = (HERE / 'MainActivity.kt').read_text()
        overlay = (HERE / 'apply_overlay.py').read_text()
        self.assertIn('FrogMediaPresence.register(this, flutterEngine)', activity)
        self.assertIn('FrogMediaPresence.unregister(flutterEngine)', activity)
        self.assertIn('"FrogMediaPresence.kt"', overlay)
        for dangerous in ('android.permission.RECORD_AUDIO',
                          'android.permission.MEDIA_CONTENT_CONTROL',
                          'android.permission.QUERY_ALL_PACKAGES',
                          'android.permission.BIND_NOTIFICATION_LISTENER_SERVICE'):
            self.assertNotIn(dangerous, overlay)

if __name__ == '__main__': unittest.main()
