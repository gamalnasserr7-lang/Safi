"""RUNPATH بعد التحضير: كل مكتبة لازم تلاقي جيرانها في نفس المجلد.

الحالة الحقيقية: نسخ WebP كانت بتتحط بعد حلقة التصحيح، فتفضل شايلة مسار
Termux، واللينكر يقول "library libsharpyuv.so not found" والملف جنبها.
"""
import ast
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
    def test_every_staged_lib_is_origin(self):
        """المجلد المتحضّر مخرج سكربت: حالته الصح إن كل مكتبة فيه $ORIGIN.

        قبل كده كان الاختبار ده بيتأكد إن libwebp لسه على مسار Termux، وده
        بيبقى صح بس في شجرة لسه ماتحضّرتش. أول تشغيل حقيقي للتحضير بيصلّح
        الملف، فالاختبار كان بيبقى أحمر بعد أي تحضير — تحقق من حالة وسيطة
        مش من الشرط. الشرط اللي بيهم هو ده.
        """
        for path in sorted(STAGE.glob('*.so')):
            self.assertEqual(
                stage.runpath_of(path.read_bytes()),
                '$ORIGIN',
                f'{path.name} مش $ORIGIN في المجلد المتحضّر',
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


class StageOrderTest(unittest.TestCase):
    """مفيش اسم في `stage` بيتقرا قبل ما يتعرّف.

    الحالة الحقيقية: بلوك فحص الـRUNPATH كان بيقرا `staged_names` قبل
    تعريفها بستة سطور، فكل تشغيل بيموت بـUnboundLocalError قبل ما يكتب
    المانيفست. الاختبار ده بيفحص الترتيب في الكود نفسه، لأن تشغيل
    `stage()` الحقيقي بينزّل ٢٠٠ م.ب من AARs.
    """

    def test_stage_reads_no_name_before_defining_it(self):
        source = (ROOT / 'scripts' / 'stage_ffmpeg_jnilibs.py').read_text(encoding='utf-8')
        tree = ast.parse(source)
        functions = [node for node in ast.walk(tree) if isinstance(node, ast.FunctionDef)]
        stage_fn = next((node for node in functions if node.name == 'stage'), None)
        self.assertIsNotNone(stage_fn, 'دالة stage مش موجودة')

        defined = {}
        for stmt in ast.walk(stage_fn):
            targets = []
            if isinstance(stmt, ast.Assign):
                targets = stmt.targets
            elif isinstance(stmt, (ast.AnnAssign, ast.AugAssign)):
                targets = [stmt.target]
            for target in targets:
                for name in ast.walk(target):
                    if isinstance(name, ast.Name):
                        defined.setdefault(name.id, stmt.lineno)

        # متغيّرات الحلقات والفهم (for x in ...) نطاقها الحلقة نفسها، مش
        # الدالة، فمابتتحسبش تعريفًا متأخرًا.
        loop_names = set()
        for node in ast.walk(stage_fn):
            if isinstance(node, (ast.For, ast.AsyncFor, ast.comprehension)):
                for name in ast.walk(node.target):
                    if isinstance(name, ast.Name):
                        loop_names.add(name.id)

        loads = {}
        for node in ast.walk(stage_fn):
            if isinstance(node, ast.Name) and isinstance(node.ctx, ast.Load):
                loads.setdefault(node.id, []).append(node.lineno)

        for name, line in defined.items():
            if name in loop_names:
                continue
            early = sorted(load for load in loads.get(name, []) if load < line)
            self.assertEqual(
                early,
                [],
                f'`{name}` بيتقرا في السطر {early} قبل تعريفه في السطر {line}',
            )


if __name__ == '__main__':
    unittest.main()
