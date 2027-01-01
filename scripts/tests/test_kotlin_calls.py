"""اختبارات فاحص نداءات Kotlin: الحالتين اللي ضربوا فعلًا في البناء ده."""
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import check_kotlin_calls as checker  # noqa: E402


def run(source: str):
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / 'Sample.kt'
        path.write_text(source, encoding='utf-8')
        errors, count = checker.check([Path(tmp)])
        return errors, count


class KotlinNamedArgsTest(unittest.TestCase):
    def test_correct_call_passes(self):
        errors, count = run('''
class Sample {
    fun burn(ok: Boolean, stage: String, detail: String, path: String = "") {
    }

    fun use() {
        burn(ok = true, stage = "-", detail = "x", path = "y")
    }
}
''')
        self.assertEqual(count, 1)
        self.assertEqual(errors, [])

    def test_shadowed_local_function_rejects_trim_names(self):
        """الخطأ الأول: done بتاع الحرق اتنده بأسماء بارامترات done بتاع القص."""
        errors, count = run('''
class Sample {
    fun trimVideo() {
        fun done(ok: Boolean, stage: String, detail: String, path: String = "",
                 mode: String = "-", durIn: Int = -1, durOut: Int = -1) {
        }
        done(true, "-", "name", "path", mode = "copy", durIn = 1, durOut = 2)
    }

    fun burnSubtitles() {
        fun done(ok: Boolean, stage: String, detail: String, path: String = "") {
        }
        done(
            true,
            "-",
            "name",
            "path",
            mode = "copy",
            durIn = 1,
            durOut = 2,
        )
    }
}
''')
        self.assertEqual(count, 1)
        self.assertEqual(len(errors), 3)
        for name in ('mode', 'durIn', 'durOut'):
            self.assertTrue(any(f"'{name}'" in error for error in errors), name)
        self.assertTrue(all('burnSubtitles' in error or 'Sample.kt' in error for error in errors))

    def test_unresolved_parameter_name(self):
        """الخطأ التاني: اسم بارامتر مش موجود في التوقيع خالص."""
        errors, count = run('''
class Sample {
    fun probe(streams: List<String>) {
    }

    fun use(audioUrl: String) {
        probe(expectedStreams = listOf(audioUrl))
    }
}
''')
        self.assertEqual(count, 1)
        self.assertEqual(len(errors), 1)
        self.assertIn("'expectedStreams'", errors[0])
        self.assertIn('streams', errors[0])

    def test_qualified_call_uses_the_owner_declaration(self):
        """نداء على object تاني: بيتقارن بتوقيعه هو، مش بدالة محلية بنفس الاسم."""
        errors, count = run('''
object MediaStoreSaver {
    fun publishText(context: String, file: String, mime: String,
                    relativeDir: String = "") : String {
        return ""
    }
}

class Sample {
    fun publishText(call: String, result: String) {
    }

    fun use() {
        val moved = MediaStoreSaver.publishText(
            "ctx",
            "file",
            "text/vtt",
            relativeDir = "Movies/Safi",
        )
    }
}
''')
        self.assertEqual(count, 1)
        self.assertEqual(errors, [])

    def test_comments_and_strings_are_ignored(self):
        errors, count = run('''
class Sample {
    fun burn(ok: Boolean) {
    }

    fun use() {
        // burn(nope = 1) في تعليق
        val text = "burn(nope = 1)"
        burn(ok = true)
    }
}
''')
        self.assertEqual(errors, [])


if __name__ == '__main__':
    unittest.main()
