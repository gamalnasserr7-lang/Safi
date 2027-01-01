#!/usr/bin/env python3
"""اختبارات سلبية لفحوص المكتبات: كل فحص لازم يفشل لما لازم يفشل.

الفحص اللي اتجرب على الحالة السليمة بس مش فحص. هنا بنبني ELF صناعي وAPK
صناعي، وبنشغّل السكربتات الحقيقية على حالات الفشل المتوقعة.
"""

from __future__ import annotations

import struct
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent
CHECK_APK = SCRIPTS / "check_apk_native.py"
CHECK_ZIPALIGN = SCRIPTS / "check_zipalign.py"
ABI = "arm64-v8a"

# جذور القافلة: من غيرهم الفحص بيفشل بحق، فبنحطهم في كل حزمة سليمة.
ROOTS = (
    "libffmpeg.so",
    "libavcodec61.so",
    "libavformat61.so",
    "libavfilter10.so",
    "libavutil59.so",
    "libswscale8.so",
    "libswresample5.so",
    "libavdevice61.so",
)


def elf64(
    needed: tuple[str, ...] = (),
    soname: str | None = None,
    runpath: str | None = None,
) -> bytes:
    """ملف ELF64 ARM64 صغير: هيدر + PT_LOAD + PT_DYNAMIC + جدول نصوص."""
    strings = bytearray(b"\0")
    offsets: dict[str, int] = {}

    def add(name: str) -> int:
        if name in offsets:
            return offsets[name]
        offset = len(strings)
        strings.extend(name.encode("utf-8") + b"\0")
        offsets[name] = offset
        return offset

    entries: list[tuple[int, int]] = [(1, add(name)) for name in needed]
    if soname:
        entries.append((14, add(soname)))
    if runpath:
        entries.append((29, add(runpath)))  # DT_RUNPATH
    entries.append((5, 0))  # DT_STRTAB — بيتظبط تحت
    entries.append((10, len(strings)))  # DT_STRSZ
    entries.append((0, 0))

    phentsize = 56
    phnum = 2
    phoff = 64
    dyn_off = phoff + phentsize * phnum
    dyn_size = len(entries) * 16
    str_off = dyn_off + dyn_size
    total = str_off + len(strings)

    ident = b"\x7fELF" + bytes([2, 1, 1, 0]) + bytes(8)
    header = ident + struct.pack(
        "<HHIQQQIHHHHHH",
        3,  # ET_DYN
        183,  # AArch64
        1,
        0,  # e_entry
        phoff,
        0,  # e_shoff: مفيش سكشنات
        0,
        64,
        phentsize,
        phnum,
        64,
        0,
        0,
    )
    assert len(header) == 64

    def phdr(kind: int, flags: int, offset: int, vaddr: int, size: int, align: int) -> bytes:
        return struct.pack("<IIQQQQQQ", kind, flags, offset, vaddr, vaddr, size, size, align)

    load = phdr(1, 6, 0, 0, total, 0x4000)
    dynamic = phdr(2, 6, dyn_off, dyn_off, dyn_size, 8)

    body = bytearray(header + load + dynamic)
    assert len(body) == dyn_off
    for tag, value in entries:
        if tag == 5:
            value = str_off
        body.extend(struct.pack("<QQ", tag, value))
    assert len(body) == str_off
    body.extend(strings)
    return bytes(body)


def zip_payload(*blobs: bytes) -> bytes:
    """حمولة الـAAR: ZIP بامتداد .so فيه مكتبات."""
    import io as _io

    buffer = _io.BytesIO()
    with zipfile.ZipFile(buffer, "w", zipfile.ZIP_DEFLATED) as archive:
        for index, blob in enumerate(blobs):
            archive.writestr(f"usr/lib/libpart{index}.so", blob)
    return buffer.getvalue()


def make_apk(path: Path, entries: dict[str, bytes]) -> None:
    with zipfile.ZipFile(path, "w") as archive:
        for name, blob in entries.items():
            archive.writestr(f"lib/{ABI}/{name}", blob)


def make_stage(path: Path, entries: dict[str, bytes]) -> Path:
    abi = path / ABI
    abi.mkdir(parents=True, exist_ok=True)
    for name, blob in entries.items():
        # الحمولات المضغوطة مش من التحضير: بتيجي من الـAAR زي ما هي.
        if name.endswith(".zip.so"):
            continue
        (abi / name).write_bytes(blob)
    staged = [name for name in entries if not name.endswith(".zip.so")]
    (path / "manifest.txt").write_text("\n".join(sorted(staged)) + "\n", encoding="utf-8")
    return path


def run_check(apk: Path, stage: Path | None, *extra: str) -> subprocess.CompletedProcess[str]:
    command = [sys.executable, str(CHECK_APK), str(apk), "--no-stage"]
    if stage is not None:
        command += ["--stage-dir", str(stage)]
    command += list(extra)
    return subprocess.run(command, capture_output=True, text=True, check=False)


class CheckApkTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp = Path(self._tmp.name)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def base(self) -> dict[str, bytes]:
        entries = {name: elf64(soname=name) for name in ROOTS}
        # الحمولتين اللي الـAAR بيشحنهما بامتداد .so: الفحص بيفتحهم، فلازم
        # يكونوا في الحزمة السليمة وإلا الفحص بيفشل على غيابهم.
        payload = zip_payload(elf64(soname="libavcodec61.so"))
        entries["libffmpeg.zip.so"] = payload
        entries["libpython.zip.so"] = payload
        return entries

    def test_clean_apk_passes(self) -> None:
        apk = self.tmp / "app.apk"
        entries = self.base()
        make_apk(apk, entries)
        stage = make_stage(self.tmp / "stage", entries)
        done = run_check(apk, stage)
        self.assertEqual(done.returncode, 0, done.stdout + done.stderr)

    def test_payload_with_termux_path_fails(self) -> None:
        entries = self.base()
        termux = elf64(soname="libavcodec61.so", runpath="/data/data/com.termux/files/usr/lib")
        entries["libffmpeg.zip.so"] = zip_payload(termux)
        apk = self.tmp / "app.apk"
        make_apk(apk, entries)
        stage = make_stage(self.tmp / "stage", entries)
        done = run_check(apk, stage)
        self.assertEqual(done.returncode, 1)
        self.assertIn("مسار Termux", done.stdout)

    def test_payload_with_unresolved_needed_fails(self) -> None:
        entries = self.base()
        orphan = elf64(needed=("libghost.so.9",), soname="libavcodec61.so")
        entries["libffmpeg.zip.so"] = zip_payload(orphan)
        apk = self.tmp / "app.apk"
        make_apk(apk, entries)
        stage = make_stage(self.tmp / "stage", entries)
        done = run_check(apk, stage)
        self.assertEqual(done.returncode, 1)
        self.assertIn("libghost.so.9", done.stdout)

    def test_payload_library_without_elf_fails(self) -> None:
        entries = self.base()
        entries["libffmpeg.zip.so"] = zip_payload(b"not an elf at all")
        apk = self.tmp / "app.apk"
        make_apk(apk, entries)
        stage = make_stage(self.tmp / "stage", entries)
        done = run_check(apk, stage)
        self.assertEqual(done.returncode, 1)
        self.assertIn("مفيش مكتبة ELF", done.stdout)

    def test_missing_staged_library_fails(self) -> None:
        entries = self.base()
        extra = elf64(soname="libmissing.so")
        apk = self.tmp / "app.apk"
        make_apk(apk, entries)
        stage = make_stage(self.tmp / "stage", {**entries, "libmissing.so": extra})
        done = run_check(apk, stage)
        self.assertEqual(done.returncode, 1)
        self.assertIn("libmissing.so: متوقعة من التحضير ومش في الحزمة", done.stdout)

    def test_non_elf_in_manifest_fails(self) -> None:
        entries = self.base()
        apk = self.tmp / "app.apk"
        make_apk(apk, {**entries, "libbogus.so": b"PK\x03\x04payload"})
        stage = make_stage(
            self.tmp / "stage", {**entries, "libbogus.so": b"PK\x03\x04payload"}
        )
        done = run_check(apk, stage)
        self.assertEqual(done.returncode, 1)
        self.assertIn("libbogus.so: في manifest.txt ومش ELF", done.stdout)

    def test_non_elf_outside_manifest_is_skipped(self) -> None:
        entries = self.base()
        apk = self.tmp / "app.apk"
        # مدخل غير ELF جاي من الـAAR باسم .so عادي: بيتخطى. الحمولتين
        # المضغوطتين (libffmpeg.zip.so/libpython.zip.so) بقى لهم فحص خاص
        # بيفتحهم، فمش بيستخدموا المسار ده.
        make_apk(apk, {**entries, "libqjs.so": b"not an elf"})
        stage = make_stage(self.tmp / "stage", entries)
        done = run_check(apk, stage)
        self.assertEqual(done.returncode, 0, done.stdout)
        self.assertIn("libqjs.so: مش ELF جوّه .so — بيتخطى", done.stdout)
        self.assertNotIn("خطأ: libqjs.so", done.stdout)

    def test_broken_dt_needed_fails(self) -> None:
        # libexpat.so.1 مطلوب والموجود libexpat1.so: ده بالظبط اللي وقف الـrun.
        entries = self.base()
        entries["libavformat61.so"] = elf64(
            needed=("libexpat.so.1",), soname="libavformat61.so"
        )
        entries["libexpat1.so"] = elf64(soname="libexpat1.so")
        apk = self.tmp / "app.apk"
        make_apk(apk, entries)
        stage = make_stage(self.tmp / "stage", entries)
        done = run_check(apk, stage)
        self.assertEqual(done.returncode, 1)
        self.assertIn("DT_NEEDED libexpat.so.1 مش موجود في الحزمة", done.stdout)

    def test_two_errors_are_both_reported(self) -> None:
        entries = self.base()
        entries["libavcodec61.so"] = elf64(needed=("libmissing_dep.so",), soname="libavcodec61.so")
        apk = self.tmp / "app.apk"
        make_apk(apk, entries)
        stage = make_stage(
            self.tmp / "stage", {**entries, "libgone.so": elf64(soname="libgone.so")}
        )
        done = run_check(apk, stage)
        self.assertEqual(done.returncode, 1)
        self.assertIn("libgone.so: متوقعة من التحضير ومش في الحزمة", done.stdout)
        self.assertIn("libmissing_dep.so مش موجود في الحزمة", done.stdout)

    def test_system_libz_is_allowed(self) -> None:
        # مكتبة تالتة بتربط على libz.so بتاعة أندرويد: ده سليم، مش ناقص.
        entries = self.base()
        entries["libavcodec61.so"] = elf64(needed=("libz.so",), soname="libavcodec61.so")
        apk = self.tmp / "app.apk"
        make_apk(apk, entries)
        stage = make_stage(self.tmp / "stage", entries)
        done = run_check(apk, stage)
        self.assertEqual(done.returncode, 0, done.stdout)

    def test_missing_libz1_fails(self) -> None:
        # نسخة التحضير اسمها libz1.so: لو مكتبة بتطلبها ومش في الحزمة، ده فشل.
        entries = self.base()
        entries["libavformat61.so"] = elf64(needed=("libz1.so",), soname="libavformat61.so")
        apk = self.tmp / "app.apk"
        make_apk(apk, entries)
        stage = make_stage(self.tmp / "stage", entries)
        done = run_check(apk, stage)
        self.assertEqual(done.returncode, 1, done.stdout)
        self.assertIn("libz1.so", done.stdout)
        self.assertIn("المتوقع libz1.so", done.stdout)

    def test_missing_root_family_fails(self) -> None:
        entries = {name: elf64(soname=name) for name in ROOTS if not name.startswith("libswscale")}
        apk = self.tmp / "app.apk"
        make_apk(apk, entries)
        stage = make_stage(self.tmp / "stage", entries)
        done = run_check(apk, stage)
        self.assertEqual(done.returncode, 1)
        self.assertIn("مفيش جذر libswscale*.so", done.stdout)

    def test_extract_native_libs_true_passes(self) -> None:
        entries = self.base()
        apk = self.tmp / "app.apk"
        make_apk(apk, entries)
        stage = make_stage(self.tmp / "stage", entries)
        fake = self.tmp / "aapt2"
        fake.write_text(
            "#!/bin/sh\n"
            "echo 'E: application (line=1)'\n"
            "echo 'A: http://schemas.android.com/apk/res/android:extractNativeLibs(0x01010000)=true'\n",
            encoding="utf-8",
        )
        fake.chmod(0o755)
        done = run_check(apk, stage, "--aapt2", str(fake))
        self.assertEqual(done.returncode, 0, done.stdout)

    def test_extract_native_libs_false_fails(self) -> None:
        entries = self.base()
        apk = self.tmp / "app.apk"
        make_apk(apk, entries)
        stage = make_stage(self.tmp / "stage", entries)
        fake = self.tmp / "aapt2"
        fake.write_text(
            "#!/bin/sh\n"
            "echo 'A: http://schemas.android.com/apk/res/android:extractNativeLibs(0x01010000)=false'\n",
            encoding="utf-8",
        )
        fake.chmod(0o755)
        done = run_check(apk, stage, "--aapt2", str(fake))
        self.assertEqual(done.returncode, 1)
        self.assertIn("extractNativeLibs=false", done.stdout)


    def test_unpatched_aar_ffmpeg_is_informational(self) -> None:
        # الـAAR بيشحن libffmpeg.so بأسماء مرقّمة قديمة، والتطبيق بيشغّل
        # libffmpeg_pp.so بدله. مطالبات الملف القديم بتتطبع للمعلومة.
        entries = self.base()
        entries["libffmpeg_pp.so"] = elf64(
            needed=("libavformat61.so", "libavcodec61.so"), soname=None
        )
        entries["libffmpeg.so"] = elf64(needed=("libavformat.so.61",), soname="libffmpeg.so")
        apk = self.tmp / "app.apk"
        make_apk(apk, entries)
        stage = make_stage(self.tmp / "stage", {**entries, "libffmpeg.so": entries["libffmpeg.so"]})
        # libffmpeg.so مش من التحضير في الواقع: بنشيله من manifest والقرص.
        stage = make_stage(
            self.tmp / "stage2",
            {k: v for k, v in entries.items() if k != "libffmpeg.so"},
        )
        done = run_check(apk, stage)
        self.assertEqual(done.returncode, 0, done.stdout)
        self.assertIn("للمعلومة: libffmpeg.so: محتاج libavformat.so.61", done.stdout)

    def test_missing_staged_av_library_fails(self) -> None:
        entries = self.base()
        entries["libffmpeg_pp.so"] = elf64(needed=("libavformat61.so",), soname=None)
        entries.pop("libavformat61.so")
        apk = self.tmp / "app.apk"
        make_apk(apk, entries)
        stage = make_stage(self.tmp / "stage", {**entries, "libavformat61.so": elf64(soname="libavformat61.so")})
        done = run_check(apk, stage)
        self.assertEqual(done.returncode, 1, done.stdout)
        self.assertIn("libavformat61.so", done.stdout)

    def test_missing_patched_executable_fails(self) -> None:
        # libffmpeg_pp.so متحضّر وموجود في manifest، ومش في الحزمة: التطبيق
        # هيرجع لنسخة الـAAR اللي بتطلب أسماء مرقّمة مش موجودة.
        entries = self.base()
        apk = self.tmp / "app.apk"
        make_apk(apk, entries)
        stage = make_stage(
            self.tmp / "stage",
            {**entries, "libffmpeg_pp.so": elf64(soname=None)},
        )
        done = run_check(apk, stage)
        self.assertEqual(done.returncode, 1, done.stdout)
        self.assertIn("libffmpeg_pp.so متحضّر ومش في الحزمة", done.stdout)


class ZipalignTests(unittest.TestCase):
    def run_zip(self, text: str, code: int) -> subprocess.CompletedProcess[str]:
        with tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False) as handle:
            handle.write(text)
            path = handle.name
        try:
            return subprocess.run(
                [sys.executable, str(CHECK_ZIPALIGN), str(code), path],
                capture_output=True,
                text=True,
                check=False,
            )
        finally:
            Path(path).unlink(missing_ok=True)

    def test_compressed_misaligned_is_warning(self) -> None:
        # مدخل مضغوط: محاذاة الـzip مش منطبقة عليه، فالفشل هنا تحذير.
        out = "         1234        4321  lib/arm64-v8a/libavcodec61.so (BAD - 2) (compressed)\n"
        done = self.run_zip(out, 1)
        self.assertEqual(done.returncode, 0, done.stdout)
        self.assertIn("تحذير", done.stdout)

    def test_uncompressed_misaligned_fails(self) -> None:
        # مدخل مش مضغوط: بيتقرأ من الحزمة مباشرة، فالفشل هنا فشل حقيقي.
        out = "         1234        4321  lib/arm64-v8a/libavcodec61.so (BAD - 2)\n"
        done = self.run_zip(out, 1)
        self.assertEqual(done.returncode, 1, done.stdout)
        self.assertIn("خطأ", done.stdout)

    def test_non_library_misaligned_fails(self) -> None:
        out = "         1234        4321  resources.arsc (BAD - 2)\n"
        done = self.run_zip(out, 1)
        self.assertEqual(done.returncode, 1, done.stdout)

    def test_all_ok_passes(self) -> None:
        out = (
            "         1234        4321  lib/arm64-v8a/libavcodec61.so (OK - compressed)\n"
            "         1234        4321  AndroidManifest.xml (OK - compressed)\n"
        )
        done = self.run_zip(out, 0)
        self.assertEqual(done.returncode, 0, done.stdout)


if __name__ == "__main__":
    unittest.main()
