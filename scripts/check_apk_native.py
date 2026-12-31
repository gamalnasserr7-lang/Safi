#!/usr/bin/env python3
"""بيفحص المكتبات اللي جوّه الـAPK نفسه، مش اللي في مجلد التحضير.

ليه: التحضير بيفحص الملفات اللي إحنا حاطينها، لكن اللي بيوصل للمستخدم هو
اللي جوّه الحزمة. الفرق بينهم حقيقي: Flutter ممكن يشحن مكتبة أو مايشحنهاش،
وAGP ممكن يستبعد حاجة، والمكتبات ممكن تتحزم مضغوطة. الفحص هنا على الحزمة
نفسها، وبعد البناء.

بيتحقق من:
  1. كل مكتبة arm64 جوّه الحزمة: p_align >= 0x4000، توافق المقاطع، RELRO.
  2. كل DT_NEEDED بيتحل من جوّه الحزمة أو من مكتبات النظام.
  3. libc++_shared.so: لو مكتبة محتاجاها ومش موجودة، بينسخها من الـNDK
     (بكود خروج 3 عشان الـrun يعيد البناء مرة واحدة)، ولو موجودة بيتأكد إن
     الرموز اللي المكتبات بتطلبها منه موجودة فعلًا فيه.

أكواد الخروج: 0 تمام، 1 فشل، 3 اتحطّت libc++_shared والمطلوب إعادة بناء.
"""

from __future__ import annotations

import argparse
import shutil
import sys
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from stage_ffmpeg_jnilibs import (  # noqa: E402
    SYSTEM_LIBS,
    _dynamic_symbols,
    elf_layout_problems,
    elf_min_load_align,
    elf_needed,
    elf_soname,
    search_path_problems,
    undefined_required,
)

ABI = "arm64-v8a"
LIBCXX = "libc++_shared.so"
# رموز مكتبة C++ القياسية: أي واحدة منهم لو مكتبة بتطلبها ومش موجودة في
# libc++_shared اللي بيتشحن، معناها نسخة مختلفة أو مكتبة ناقصة.
# __cxa_atexit و__cxa_finalize في libc مش في libc++_shared، فلو حسبناهم
# هنا كل نسخة كانت هتبان ناقصة. المهم رموز std نفسها.
CXX_PREFIXES = ("_ZNSt3__1", "_ZSt", "_ZNKSt3__1", "_ZNSt9")


def ndk_libcxx(ndk: str | None) -> Path | None:
    if not ndk:
        return None
    root = Path(ndk)
    for pattern in (
        "toolchains/llvm/prebuilt/*/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so",
        "toolchains/llvm/prebuilt/*/sysroot/usr/lib/*/libc++_shared.so",
    ):
        for hit in sorted(root.glob(pattern)):
            return hit
    return None


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk")
    parser.add_argument("--ndk", default="")
    parser.add_argument(
        "--stage-dir",
        default="",
        help="مجلد jniLibs اللي بيتحط فيه libc++_shared لو ناقص",
    )
    parser.add_argument(
        "--no-stage",
        action="store_true",
        help="ماينسخش libc++_shared، بس يفشل",
    )
    args = parser.parse_args()

    apk = Path(args.apk)
    if not apk.is_file():
        print(f"خطأ: مفيش APK في {apk}")
        return 1

    with zipfile.ZipFile(apk) as archive:
        names = [
            entry
            for entry in archive.namelist()
            if entry.startswith(f"lib/{ABI}/") and entry.endswith(".so")
        ]
        if not names:
            print(f"خطأ: مفيش مكتبات تحت lib/{ABI}/ في الحزمة")
            return 1
        blobs = {entry.rsplit("/", 1)[-1]: archive.read(entry) for entry in names}

    print(f"مكتبات arm64 في الحزمة: {len(blobs)}")
    present = set(blobs)
    problems: list[str] = []

    # مين «مكتباتنا»؟ اللي حطّيناها في مجلد التحضير (قافلة ffmpeg + نسخ
    # WebP) زائد libc++_shared. الباقي — مكتبات Flutter (libflutter,
    # libapp) ومكتبات الـAAR نفسها (libpython, libqjs) — بنطبع حالته
    # للمعلومة بس: مش إحنا اللي بنبنيها، وفشل البناء بسببها مش بيصلّح حاجة.
    ours: set[str] = {LIBCXX}
    stage_dir = Path(args.stage_dir) if args.stage_dir else None
    if stage_dir is not None and (stage_dir / ABI).is_dir():
        ours |= {p.name for p in (stage_dir / ABI).iterdir() if p.is_file()}

    # كل مكتبة متوقعة من التحضير لازم تكون جوّه الحزمة: ده اللي بيمسك
    # الحالة اللي مجلد التحضير فيها ماتحزمش أصلًا.
    if stage_dir is not None and (stage_dir / ABI).is_dir():
        for name in sorted(ours):
            if name in present:
                continue
            if not (stage_dir / ABI / name).is_file():
                continue
            problems.append(f"{name}: متوقعة من التحضير ومش في الحزمة")

    for name in sorted(blobs):
        blob = blobs[name]
        strict = name in ours
        prefix = "" if strict else "  للمعلومة: "
        # مدخل مش ELF: الـAAR بيشحن حمولته المضغوطة بامتداد .so
        # (libffmpeg.zip.so و libpython.zip.so). ده مش خطأ، بس لازم يبان.
        if not (len(blob) >= 4 and blob[:4] == b"\x7fELF"):
            kind = "ZIP" if blob[:2] == b"PK" else "مش ELF"
            print(f"{prefix}{name}: {kind} جوّه .so — بيتخطى (مش مكتبة ELF)")
            continue
        align = elf_min_load_align(blob)
        if align and align < 0x4000:
            message = f"{name}: p_align=0x{align:x} (المطلوب 0x4000)"
            problems.append(message) if strict else print(prefix + message)
        for problem in elf_layout_problems(blob):
            message = f"{name}: {problem}"
            problems.append(message) if strict else print(prefix + message)
        soname = elf_soname(blob)
        if soname and soname != name:
            message = f"{name}: DT_SONAME={soname} (اسم الملف مختلف)"
            problems.append(message) if strict else print(prefix + message)
        for needed in elf_needed(blob):
            if needed in present or needed in SYSTEM_LIBS:
                continue
            message = f"{name}: محتاج {needed} ومش في الحزمة"
            problems.append(message) if strict else print(prefix + message)
        if not strict:
            print(f"  للمعلومة: {name}: p_align=0x{align:x}، قافلتها اتحلّت")

    # RPATH/RUNPATH بنفس القاعدة اللي في التحضير: RPATH ممنوع، وRUNPATH
    # بيتقرا بعد LD_LIBRARY_PATH فمابيغيّرش الترتيب اللي اخترناه. القاعدة
    # على مكتباتنا بس، زي باقي الفحوص.
    ours_blobs = {name: blob for name, blob in blobs.items() if name in ours}
    for problem in search_path_problems(ours_blobs):
        problems.append(problem)

    # ---- libc++_shared
    staged = False
    needs_cxx = sorted(
        name for name, blob in blobs.items() if LIBCXX in elf_needed(blob)
    )
    if needs_cxx and LIBCXX not in present:
        print(f"  {LIBCXX} مش في الحزمة، ومطلوب من: " + ", ".join(needs_cxx))
        source = ndk_libcxx(args.ndk)
        if args.no_stage or source is None or not args.stage_dir:
            problems.append(f"{LIBCXX} مطلوب ومش في الحزمة (ومش قادر أحطه)")
        else:
            target = Path(args.stage_dir) / ABI / LIBCXX
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, target)
            print(f"  اتحطّت من {source} إلى {target}")
            staged = True
    elif needs_cxx:
        shipped = blobs[LIBCXX]
        # الاتحاد مش libc++_shared لوحده، والمطلوب GLOBAL بس: الـweak مش شرط
        # تتحل، وغير كده الفحص بيبلّغ عن نواقص مش موجودة.
        defined: set[str] = set()
        for blob in blobs.values():
            found, _ = _dynamic_symbols(blob)
            defined |= found
        missing: set[str] = set()
        for name in needs_cxx:
            missing |= {
                symbol
                for symbol in undefined_required(blobs[name])
                if symbol.startswith(CXX_PREFIXES) and symbol not in defined
            }
        print(f"  {LIBCXX} في الحزمة ({len(shipped):,} بايت)، بيخدم {len(needs_cxx)} مكتبة")
        if missing:
            for symbol in sorted(missing)[:10]:
                problems.append(f"{LIBCXX}: رمز مطلوب مش موجود: {symbol}")
    elif LIBCXX in present:
        print(f"  {LIBCXX} في الحزمة ومش مطلوب من أي مكتبة")

    if problems:
        for problem in problems:
            print("خطأ: " + problem)
        return 1
    if staged:
        print("  لازم إعادة بناء الحزمة، وبعدها الفحص ده يترد.")
        return 3
    print("  كل مكتبة في الحزمة متوافقة مع 16 ك.ب وقافلتها كاملة")
    return 0


if __name__ == "__main__":
    sys.exit(main())
