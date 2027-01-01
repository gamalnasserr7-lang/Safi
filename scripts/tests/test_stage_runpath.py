"""RUNPATH بعد التحضير: كل مكتبة لازم تلاقي جيرانها في نفس المجلد.

الحالة الحقيقية: نسخ WebP كانت بتتحط بعد حلقة التصحيح، فتفضل شايلة مسار
Termux، واللينكر يقول "library libsharpyuv.so not found" والملف جنبها.
"""
import importlib.util
import shutil
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
STAGE = ROOT / 'android' / 'android' / 'staged-ffmpeg-jnilibs' / 'arm64-v8a'

spec = importlib.util.spec_from_file_location('stage', ROOT / 'scripts' / 'stage_ffmpeg_jnilibs.py')
stage = importlib.util.module_from_spec(spec)
spec.loader.exec_module(stage)


@unittest.skipUnless((STAGE / 'libwebp.so').is_file(), 'staged libs not present')
class RunpathTest(unittest.TestCase):
    def test_webp_libs_start_on_the_termux_path(self):
        """النسخة اللي في الشجرة لسه على مسار Termux: ده اللي التحضير بيصلّحه."""
        self.assertEqual(
            stage.runpath_of((STAGE / 'libwebp.so').read_bytes()),
            '/data/data/com.termux/files/usr/lib',
        )

    def test_patch_moves_every_staged_lib_to_origin(self):
        with tempfile.TemporaryDirectory() as tmp:
            for name in ('libwebp.so', 'libwebpmux.so', 'libsharpyuv.so'):
                target = Path(tmp) / name
                shutil.copy(STAGE / name, target)
                blob = bytearray(target.read_bytes())
                stage.patch_names(blob, {})
                target.write_bytes(blob)
                self.assertEqual(
                    stage.runpath_of(target.read_bytes()),
                    '$ORIGIN',
                    f'{name} لسه مش $ORIGIN بعد التصحيح',
                )


if __name__ == '__main__':
    unittest.main()
