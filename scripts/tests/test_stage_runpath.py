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


def _dynamic_tag_offset(blob: bytes, tag: int) -> int | None:
    """إزاحة الوسم المطلوب في جدول ELF الديناميكي، أو None."""
    table = stage._strtab(blob)
    if table is None:
        return None
    for found, _val, entry_off in table[2]:
        if found == tag:
            return entry_off
    return None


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

    def test_a_library_with_rpath_instead_of_runpath_fails(self):
        """DT_RPATH (الوسم 15) مكان DT_RUNPATH: اللينكر بيدوّر في المكان الغلط.

        الحالة الحقيقية على الجهاز: libwebpmux مالقاش libsharpyuv جنبه.
        """
        blob = bytearray((STAGE / 'libwebpmux.so').read_bytes())
        tag_off = _dynamic_tag_offset(bytes(blob), 29)
        self.assertIsNotNone(tag_off, 'مفيش DT_RUNPATH في المكتبة المرجعية')
        blob[tag_off : tag_off + 8] = (15).to_bytes(8, 'little')
        self.assertEqual(stage.rpath_of(bytes(blob)), '$ORIGIN')
        self.assertIsNone(stage.runpath_of(bytes(blob)))
        self.assertIsNotNone(stage.runpath_problem(bytes(blob)))

    def test_a_library_with_no_path_tag_at_all_fails(self):
        """«مفيش وسم مسار» كان بيعتبر نجاح، وهو بالظبط سبب فشل الأجهزة."""
        blob = bytearray((STAGE / 'libwebpmux.so').read_bytes())
        tag_off = _dynamic_tag_offset(bytes(blob), 29)
        self.assertIsNotNone(tag_off, 'مفيش DT_RUNPATH في المكتبة المرجعية')
        # 30 وسم غير مستخدم في ELF: المكتبة تبقى من غير أي مسار بحث.
        blob[tag_off : tag_off + 8] = (30).to_bytes(8, 'little')
        self.assertIsNone(stage.runpath_of(bytes(blob)))
        self.assertIsNone(stage.rpath_of(bytes(blob)))
        self.assertIsNotNone(stage.runpath_problem(bytes(blob)))

    def test_a_patched_library_has_no_path_problem(self):
        """المكتبة بعد patch_names (مسار Termux بقى $ORIGIN) عدّت الفحص."""
        blob = bytearray((STAGE / 'libwebpmux.so').read_bytes())
        stage.patch_names(blob, {})
        self.assertIsNone(stage.runpath_problem(bytes(blob)))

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
