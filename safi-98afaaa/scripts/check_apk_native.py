#!/usr/bin/env python3
"""بيفحص المكتبات اللي جوّه الـAPK نفسه، مش اللي في مجلد التحضير.

ليه: التحضير بيفحص الملفات اللي إحنا حاطينها، لكن اللي بيوصل للمستخدم هو
اللي جوّه الحزمة. الفرق بينهم حقيقي: Flutter ممكن يشحن مكتبة أو مايشحنهاش،
وAGP ممكن يستبعد حاجة، والمكتبات ممكن تتحزم مضغوطة. الفحص هنا على الحزمة
نفسها، وبعد البناء.

بيتحقق من:
  1. كل مكتبة arm64 جوّه الحزمة: p_align >= 0x4000، توافق المقاطع، RELRO.
  2. القافلة: BFS من جذور libav جوه الحزمة على DT_NEEDED الحرفي، وكل اسم
     لازم يتحل من جوّه الحزمة أو من قايمة مكتبات المنصة المسموحة. الفحص ده
     مستقل عن manifest.txt بقصد: قايمة بتتحقق من نفسها مش دليل.
  3. manifest.txt: كل اسم فيه لازم يكون في الحزمة (عدّ + الناقص).
  4. مدخلات مش ELF: بتتخطى بس لما تكون جاية من الـAAR (libffmpeg.zip.so
     وlibpython.zip.so). أي اسم في manifest.txt ومش ELF = فشل.
  5. بايتات المكتبات: مقارنة مع stripped_native_libs (اللي AGP بيحزمه
     فعلًا)، أو merged_native_libs لو الـstripping ماحصلش. اسم موجود مش
     دليل إن اللي جوّه هو اللي اتبني.
  6. libc++_shared.so: لو مطلوب ومش موجود بيتنسخ من الـNDK (كود خروج 3
     عشان الـrun يعيد البناء مرة واحدة)، ولو موجود بيتأكد إن الرموز اللي
     المكتبات بتطلبها منه موجودة فعلًا فيه.
  7. android:extractNativeLibs="true" في مانيفست الحزمة (لو --aapt2 اتبعت).
  8. حمولة الـAAR المضغوطة (libffmpeg.zip.so/libpython.zip.so): بتتفكّ على
     الجهاز، فمكتباتها بتتفحص كأنها مكتبات عادية — لكن بس اللي بتتحمّل
     منها فعلًا: مكتبة ليها نسخة في lib/ (اللي بتتحمّل بدلها)، أو مفيش
     حاجة بتطلبها، بتتطبع للمعلومة مع السبب. الباقي بيتطبّق عليه نفس
     قواعد المحاذاة والقافلة.

كل الأخطاء بتتجمع وتتطبع مرة واحدة قبل الخروج بكود غير صفر: أول خطأ بيخفي
اللي بعده، واللي بيصلّح محتاج القايمة كلها.

أكواد الخروج: 0 تمام، 1 فشل، 3 اتحطّت libc++_shared والمطلوب إعادة بناء.
"""

from __future__ import annotations

import argparse
import hashlib
import io
import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from stage_ffmpeg_jnilibs import (  # noqa: E402
    SYSTEM_LIBS,
    agp_name,
    elf_search_paths,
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
ELF_MAGIC = b"\x7fELF"

# جذور القافلة: أي مكتبة بتبدأ بأي بادئة من دول لازم تكون موجودة في الحزمة
# وELF سليم. libffmpeg.so جذر لوحده (التنفيذي اللي بيشغّل المكتبات).
ROOT_FAMILIES = (
    "libavcodec",
    "libavformat",
    "libavfilter",
    "libavutil",
    "libswscale",
    "libswresample",
    "libavdevice",
)
ROOT_EXACT = ("libffmpeg.so",)

# مكتبات المنصة اللي مسموح لمكتبة تطلبها من غير ما تكون في الحزمة.
# ملاحظة zlib: المشروع بيحضّر نسخته من الـAAR بعد تغيير الاسم (libz1.so)،
# و9 مكتبات محضّرة بتطلبها حرفيًا. وlibz.so نفسها موجودة على أندرويد كمكتبة
# منصة، ومكتبة تالتة (Flutter/plugin) ممكن تربط عليها بشكل سليم — فوجودها
# في القايمة مش تسامح مع مكتبة ناقصة: الناقص بيتفحص باسمه (libz1.so).
PLATFORM_ALLOWLIST = SYSTEM_LIBS | {
    "libOpenSLES.so",
    "libaaudio.so",
    "libcamera2ndk.so",
    "libjnigraphics.so",
    "libnativewindow.so",
    "libsqlite.so",
    "libvulkan.so",
    # zlib: مكتبة منصة موجودة على أندرويد، ومكتبة تالتة (Flutter/plugin) ممكن
    # تربط عليها بشكل سليم. اللي إحنا بنحضّره هو libz1.so (نسخة الـAAR بعد
    # تغيير الاسم)، وده بيتفحص بالاسم زي أي مكتبة تانية.
    "libz.so",
}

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


def sha256(blob: bytes) -> str:
    return hashlib.sha256(blob).hexdigest()


def fingerprint(blob: bytes) -> str:
    """بصمة بتفضل ثابتة بعد الـstripping.

    الـstripping بيشيل جدول الرموز وبيغيّر هيدر الـELF، فمقارنة البايتات
    مع نسخة ما قبل الـstrip بتفشل دايمًا وهي سليمة. اللي بيتحفظ هو اللي
    بيهم: قايمة DT_NEEDED وDT_SONAME. البصمة دي بتمسك نسخة قديمة أو غلط
    (مكتبة بتطلب حاجة تانية) من غير ما تتأثر بالـstrip.
    """
    needed = ",".join(elf_needed(blob))
    soname = elf_soname(blob) or ""
    return sha256((needed + "|" + soname).encode("utf-8"))


def find_in_dir(root: Path, name: str) -> Path | None:
    if not root or not root.is_dir():
        return None
    direct = root / ABI / name
    if direct.is_file():
        return direct
    for hit in sorted(root.rglob(name)):
        if hit.is_file():
            return hit
    return None


def compare_with_dir(
    blobs: dict[str, bytes],
    names: set[str],
    directory: str,
    label: str,
    problems: list[str],
) -> tuple[int, int]:
    """بيقارن مكتباتنا باللي في مجلد وسيط. بيرجّع (اتقارن، اتخطى)."""
    if not directory:
        return 0, 0
    root = Path(directory)
    if not root.is_dir():
        problems.append(label + ": المجلد مش موجود (" + directory + ")")
        return 0, 0
    compared = 0
    skipped = 0
    for name in sorted(names):
        blob = blobs.get(name)
        if blob is None:
            continue
        source = find_in_dir(root, name)
        if source is None:
            problems.append(label + ": " + name + " مش موجود في " + label)
            skipped += 1
            continue
        other = source.read_bytes()
        if len(other) == len(blob):
            if sha256(other) != sha256(blob):
                problems.append(label + ": " + name + " نفس الحجم ومحتوى مختلف")
            compared += 1
        else:
            # الـstripping بيغيّر الحجم. بنقارن اللي بيهم: البصمة.
            if fingerprint(other) != fingerprint(blob):
                problems.append(label + ": " + name + " بصمة الـELF مختلفة")
            compared += 1
    print(f"  {label}: اتقارن {compared}، اتخطى {skipped}")
    return compared, skipped


def manifest_attribute_problems(apk: Path, aapt2: str) -> list[str]:
    """android:extractNativeLibs في مانيفست الحزمة نفسها.

    المانيفست في الـAPK باينري (AXML)، وقراءته بالإيد مش دقيقة. aapt2 هو
    اللي بيقراه في الـCI، والحكم على مخرجاته هنا عشان يتختبر محليًا.
    """
    if not aapt2:
        return []
    try:
        done = subprocess.run(
            [aapt2, "dump", "xmltree", "--file", "AndroidManifest.xml", str(apk)],
            capture_output=True,
            text=True,
            timeout=120,
            check=False,
        )
    except (OSError, subprocess.SubprocessError) as error:
        return ["aapt2 ماشتغلش: " + str(error)]
    if done.returncode != 0:
        return ["aapt2 رجّع " + str(done.returncode) + ": " + done.stderr.strip()[:300]]
    found = re.search(
        r"extractNativeLibs\([^)]*\)=(0x[0-9a-fA-F]+|true|false)",
        done.stdout,
    )
    if found is None:
        return ["extractNativeLibs مش موجود في مانيفست الحزمة"]
    value = found.group(1).lower()
    if value in ("true", "0xffffffff"):
        return []
    return ["extractNativeLibs=" + value + " في مانيفست الحزمة (المطلوب true)"]


PAYLOAD_ENTRIES = ("libffmpeg.zip.so", "libpython.zip.so")


def _symlink_target(blob: bytes) -> str | None:
    """هدف الرابط اللين جوّه حمولة الـAAR، أو None لو المدخل مش رابط.

    الـAAR بيشحن `libbz2.so.1.0` كمدخل نصي صغير جوّه الـZIP (مش ELF)، ومحتواه
    اسم الهدف. من غير حلّه، أي DT_NEEDED على الاسم ده بيبان كأنه مش موجود.
    """
    if not blob or len(blob) > 300 or b"\0" in blob:
        return None
    try:
        text = blob.decode("utf-8").strip()
    except UnicodeDecodeError:
        return None
    if ".so" not in text or "\n" in text:
        return None
    return text


def _link_target(
    target: str,
    links: dict[str, str],
    libraries: dict[str, bytes],
) -> str | None:
    """بيمشي ورا سلسلة روابط لينة لحد ما يوصل لمكتبة ELF موجودة."""
    current = target.rsplit("/", 1)[-1]
    for _ in range(8):
        if current in libraries:
            return current
        if current not in links:
            return None
        current = links[current].rsplit("/", 1)[-1]
    return None


def _reachable_members(
    libraries: dict[str, bytes],
    by_name: dict[str, str],
    loaded: set[str],
) -> set[str]:
    """مكتبات الحمولة اللي بتتحمّل فعلًا: BFS من اللي التطبيق بيحمّله.

    البداية هي أسماء lib/ (اللي التطبيق بيحمّلها من nativeLibraryDir) ومكتبات
    النظام. كل DT_NEEDED بيتحوّل لمكتبة في الحمولة عن طريق الفهرس (SONAME،
    أو الاسم اللي AGP بيحزمه، أو رابط لين)، وبنتابع من المكتبة اللي وصلناها.
    """
    reachable: set[str] = set()
    queue = list(loaded)
    seen: set[str] = set()
    while queue:
        current = queue.pop()
        if current in seen:
            continue
        seen.add(current)
        member = by_name.get(current)
        if member is None or member in reachable:
            continue
        reachable.add(member)
        queue.extend(elf_needed(libraries[member]))
    return reachable


def payload_problems(
    apk: Path,
    present: set[str],
    problems: list[str],
    loaded_needs: frozenset[str] | set[str] = frozenset(),
) -> None:
    """حمولة الـAAR المضغوطة جوّه الحزمة.

    الحزمة فيها `libffmpeg.zip.so` و`libpython.zip.so`: ملفات ZIP بامتداد
    `.so`، والمكتبات اللي جوّاهم هي اللي التطبيق بيفكّها وقت التشغيل وبيحمّل
    منها ffmpeg. فحص سطح الحزمة كان بيتخطاها كأنها «مش ELF» — يعني أهم مكتبات
    التطبيق مكانتش بتتفحص خالص، و16 ك.ب مشكلة كانت بتظهر على الجهاز بس.

    الحمولة بتتحزم **زي ما هي** من الـAAR، ومابنكتبش عليها: مكتباتها لسه
    بـDT_RUNPATH على مسار Termux. فالسؤال اللي بيفصل خطأ عن معلومة هنا هو
    سؤال واحد: **المكتبة دي هي اللي بتتحمّل فعلًا؟**

    المكتبة بتتحمّل في حالتين:
      1. في lib/ نسخة بنفسها (بعد `agp_name`) — يبقى اللي بيتحمّل هو نسخة
         lib/، وهي متفحوصة بالكامل في الفحص اللي فوق.
      2. مفيش نسخة في lib/، لكن مكتبة بتتحمّل بتطلبها (BFS على DT_NEEDED
         من lib/ ومن مكتبات النظام) — وساعتها بتتحمّل من مجلد الحمولة اللي
         بيتفك على الجهاز.

    اللي بيتحمّل من الحمولة (strict) بيتطبّق عليه: p_align >= 0x4000، توافق
    المقاطع، ممنوع DT_RPATH، وكل DT_NEEDED بيتحل من الحمولة (بالـSONAME أو
    بالاسم اللي AGP بيحزمه أو برابط لين) أو من lib/ أو من مكتبات النظام.
    الباقي بيتطبع للمعلومة مع السبب: مكتبة في lib/ سايبة نسختها، أو مكتبة
    مفيش حاجة بتطلبها أصلًا.

    RUNPATH مش $ORIGIN معلومة مش خطأ — نفس الحكم اللي بتاخده نفس البايتات في
    lib/ (search_path_problems بترفض RPATH بس): المسار مش موجود على أي موبايل،
    وRUNPATH بيتقرا بعد LD_LIBRARY_PATH فمابيغيّرش ترتيب البحث اللي اخترناه.
    """
    with zipfile.ZipFile(apk) as archive:
        entries = {
            entry.rsplit("/", 1)[-1]: entry
            for entry in archive.namelist()
            if entry.startswith(f"lib/{ABI}/") and entry.rsplit("/", 1)[-1] in PAYLOAD_ENTRIES
        }
        if not entries:
            # حزمة اختبار أو بناء من غير الـAAR: مفيش حمولة، ومفيش حاجة
            # تتفحص. لكن لو مكتبات الـAAR نفسها موجودة والحمولة مش موجودة،
            # ده بناء ناقص ولازم يفشل.
            aar_present = sorted(
                name for name in present if name in ("libffmpeg.so", "libpython.so")
            )
            if aar_present:
                problems.append(
                    "مكتبات الـAAR موجودة (" + ", ".join(aar_present) + ") "
                    "والحمولة المضغوطة مش موجودة"
                )
            else:
                print("  للمعلومة: مفيش حمولة مضغوطة في الحزمة (ومفيش مكتبات AAR)")
            return
        # البذور: أسماء lib/، وأسماء المكتبات اللي مكتباتنا بتطلبها (حتى لو
        # مش في الحزمة، لأن ده بالظبط اللي بيخلّي نسخة الحمولة تتحمّل)،
        # ومكتبات النظام.
        loaded = set(present) | set(SYSTEM_LIBS) | PLATFORM_ALLOWLIST | set(loaded_needs)
        for name in sorted(entries):
            raw = archive.read(entries[name])
            if raw[:2] != b"PK":
                problems.append(f"{name}: متوقع ZIP جوّه .so ومش ZIP")
                continue
            try:
                inner = zipfile.ZipFile(io.BytesIO(raw))
            except Exception as error:  # noqa: BLE001
                problems.append(f"{name}: مش قادر أفتحه كـZIP ({error})")
                continue
            members = {
                member.rsplit("/", 1)[-1]: inner.read(member)
                for member in inner.namelist()
                if not member.endswith("/")
            }
            libraries = {
                member: blob
                for member, blob in members.items()
                if blob[:4] == ELF_MAGIC
            }
            print(
                f"  {name}: {len(members)} مدخل، {len(libraries)} مكتبة ELF"
                f" ({len(raw):,} بايت مضغوط)"
            )
            if not libraries:
                problems.append(f"{name}: مفيش مكتبة ELF جوّاه")
                continue
            links: dict[str, str] = {}
            for member, blob in members.items():
                target = _symlink_target(blob)
                if target is not None:
                    links[member] = target
            # فهرس بأسماء اللينكر: SONAME، والاسم اللي AGP بيحزمه، واسم
            # الملف، والروابط اللينة. DT_NEEDED بيتحل بيه بدل مطابقة حرفية
            # على اسم الملف — الحمولة بتشحن libavcodec.so.61.19.101 والاسم
            # المطلوب libavcodec.so.61.
            soname_of = {
                member: (elf_soname(blob) or member)
                for member, blob in libraries.items()
            }
            by_name: dict[str, str] = {}
            for member, soname in soname_of.items():
                by_name.setdefault(soname, member)
                by_name.setdefault(agp_name(soname), member)
                by_name.setdefault(member, member)
            for link, target in links.items():
                resolved = _link_target(target, links, libraries)
                if resolved is not None:
                    by_name.setdefault(link, resolved)
            reachable = _reachable_members(libraries, by_name, loaded)
            strict = {
                member
                for member in reachable
                if member not in present and agp_name(soname_of[member]) not in present
            }
            print(
                f"    للمعلومة: {len(reachable)} مكتبة بتتحمّل من الحمولة،"
                f" منها {len(strict)} بتتحمّل من غير نسخة في lib/"
            )
            for member in sorted(libraries):
                blob = libraries[member]
                strict_member = member in strict
                if strict_member:
                    why = ""
                elif member in reachable:
                    why = " — وفي lib/ نسخة بنفس الاسم"
                else:
                    why = " — ومش بتتحمّل: مفيش مكتبة محمّلة بتطلبها"
                layout: list[str] = []
                align = elf_min_load_align(blob)
                if align is not None and align < 0x4000:
                    layout.append(f"p_align=0x{align:x} (المطلوب 0x4000)")
                layout.extend(elf_layout_problems(blob))
                for problem in layout:
                    if strict_member:
                        problems.append(f"{name}!{member}: {problem}")
                    else:
                        print(f"    للمعلومة: {name}!{member}: {problem}{why}")
                paths = elf_search_paths(blob)
                if 15 in paths:  # DT_RPATH: بيتقرا قبل LD_LIBRARY_PATH
                    message = (
                        f"{name}!{member}: DT_RPATH ممنوع (tag 15): "
                        + ", ".join(paths[15])
                    )
                    if strict_member:
                        problems.append(message)
                    else:
                        print(f"    للمعلومة: {message}{why}")
                for tag, values in paths.items():
                    if tag != 29:
                        continue
                    for value in values:
                        if value.strip() != "$ORIGIN":
                            print(
                                f"    للمعلومة: {name}!{member}: DT_RUNPATH مش"
                                f" $ORIGIN (tag 29): {value} — بيتقرا بعد"
                                f" LD_LIBRARY_PATH، فمش بيغيّر ترتيب البحث{why}"
                            )
                # DT_NEEDED لمكتبة بتتحمّل: لازم يتحل، وإلا تحميلها بيفشل.
                for needed in elf_needed(blob):
                    if needed in by_name or needed in loaded:
                        continue
                    message = (
                        f"{name}!{member}: DT_NEEDED {needed} مش موجود في الحمولة"
                        " ولا في الحزمة"
                    )
                    if strict_member:
                        problems.append(message)
                    else:
                        print(f"    للمعلومة: {message}{why}")
            no_runpath = sum(
                1
                for blob in libraries.values()
                if not {"RPATH", "RUNPATH"} & set(elf_search_paths(blob))
            )
            if no_runpath:
                print(
                    f"    للمعلومة: {no_runpath} مكتبة من {len(libraries)}"
                    " من غير RUNPATH (اللينكر بيرجع لمسار العملية)"
                )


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
    parser.add_argument(
        "--stripped-dir",
        default="",
        help="مجلد stripped_native_libs: اللي AGP بيحزمه فعلًا (مقارنة بايت)",
    )
    parser.add_argument(
        "--merged-dir",
        default="",
        help="مجلد merged_native_libs: قبل الـstrip (مقارنة بصمة)",
    )
    parser.add_argument(
        "--aapt2",
        default="",
        help="مسار aapt2 لفحص extractNativeLibs في مانيفست الحزمة",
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
    # manifest.txt هو المصدر الوحيد للحقيقة: اللي التحضير كتبه فعلًا.
    manifest_names: set[str] = set()
    if stage_dir is not None:
        manifest_path = stage_dir / "manifest.txt"
        if manifest_path.is_file():
            manifest_names = {
                line.strip()
                for line in manifest_path.read_text(encoding="utf-8").splitlines()
                if line.strip()
            }
            print(f"manifest.txt: {len(manifest_names)} أسماء")
        else:
            problems.append("manifest.txt مش موجود في " + str(stage_dir))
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
        if not (len(blob) >= 4 and blob[:4] == ELF_MAGIC):
            kind = "ZIP" if blob[:2] == b"PK" else "مش ELF"
            # اسم متحضّر (في manifest.txt) لازم يكون ELF: الحمولات المضغوطة
            # اللي جاية من الـAAR بتتخطى، لكن مكتبة إحنا حطّينها ومش ELF
            # معناها ملف تالف بيدخل الحزمة.
            if name in manifest_names:
                problems.append(f"{name}: في manifest.txt ومش ELF ({kind})")
            else:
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
            if needed in present or needed in PLATFORM_ALLOWLIST:
                continue
            message = f"{name}: محتاج {needed} ومش في الحزمة"
            problems.append(message) if strict else print(prefix + message)
        if not strict:
            print(f"  للمعلومة: {name}: p_align=0x{align:x}، قافلتها اتحلّت")

    # RPATH/RUNPATH بنفس القاعدة اللي في التحضير: RPATH ممنوع، وRUNPATH
    # بيتقرا بعد LD_LIBRARY_PATH فمابيغيّرش الترتيب اللي اخترناه. القاعدة
    # على مكتباتنا بس، زي باقي الفحوص.
    ours_blobs = {
        name: blob
        for name, blob in blobs.items()
        if name in ours and blob[:4] == ELF_MAGIC
    }
    for problem in search_path_problems(ours_blobs):
        problems.append(problem)
    # RUNPATH لازم يكون $ORIGIN: المكتبات جاية من بناء Termux ومسارها
    # /data/data/com.termux/files/usr/lib مش موجود على أي موبايل، واللينكر
    # بيحترم RUNPATH من الملف نفسه (بخلاف LD_LIBRARY_PATH في عمليات exec).
    # أي مسار تاني متبقّي معناه إن التنفيذي هيفشل بـ"library not found".
    for name, blob in sorted(ours_blobs.items()):
        for tag, paths in elf_search_paths(blob).items():
            for path in paths:
                if path.strip() != "$ORIGIN":
                    problems.append(
                        f"{name}: مسار بحث مش $ORIGIN (tag {tag}): {path}"
                    )

    # ---- القافلة: بنبدأ من جذور libav جوه الحزمة وبنمشي DT_NEEDED حرفيًا.
    # الحلقة دي هي اللي بتمسك اسم مرقّم زي libexpat.so.1 مش موجود في الحزمة
    # (الموجود libexpat1.so)، من غير أي قايمة مكتوبة بالإيد.
    # الجذور: الملفات اللي إحنا حضرناها بس. الـAAR بيشحن libffmpeg.so و
    # libffprobe.so بأسمائها المرقّمة القديمة (libavformat.so.61...) وبيبقوا
    # في الحزمة زي ما هما؛ التطبيق مابيشغّلهمش (بيشغّل libffmpeg_pp.so اللي
    # إحنا صحّحنا أسماءه). فمطالباتهم للمكتبات بتتطبع للمعلومة، مش بتفشل
    # البناء — وإلا كل run كان هيفشل على ملف مش مستخدم أصلًا.
    roots: list[str] = []
    for exact in ROOT_EXACT:
        if exact in present and exact in ours:
            roots.append(exact)
    for family in ROOT_FAMILIES:
        matches = sorted(
            name for name in present if name.startswith(family) and name in ours
        )
        if not matches:
            problems.append("مفيش جذر " + family + "*.so في الحزمة")
        roots.extend(matches)
    for root in sorted(set(roots)):
        if blobs[root][:4] != ELF_MAGIC:
            problems.append("جذر القافلة " + root + " مش ELF")
    if not roots:
        problems.append("مفيش جذور libav في الحزمة أصلًا")
    seen: set[str] = set()
    queue = [root for root in roots if blobs.get(root, b"")[:4] == ELF_MAGIC]
    while queue:
        current = queue.pop()
        if current in seen:
            continue
        seen.add(current)
        blob = blobs.get(current)
        if blob is None or blob[:4] != ELF_MAGIC:
            continue
        for needed in elf_needed(blob):
            if needed in seen:
                continue
            if needed in present:
                queue.append(needed)
                continue
            if needed in PLATFORM_ALLOWLIST:
                continue
            hint = ""
            if needed.startswith("libz1"):
                hint = " (المتوقع libz1.so من التحضير)"
            message = f"{current}: DT_NEEDED {needed} مش موجود في الحزمة{hint}"
            if current in ours:
                problems.append(message)
            else:
                print("  للمعلومة: " + message)
    print(f"  القافلة: {len(seen)} مكتبة اتفتحت من {len(set(roots))} جذر")

    # ---- التنفيذي اللي التطبيق بيشغّله فعلًا. libffmpeg.so بتاع الـAAR
    # بيطلب أسماء مرقّمة (libavformat.so.61) مش موجودة في الحزمة، فلو النسخة
    # المصحّحة (libffmpeg_pp.so) ناقصة، المسار بيرجع لنسخة مش هتشتغل.
    if "libffmpeg_pp.so" in manifest_names and "libffmpeg_pp.so" not in present:
        problems.append("libffmpeg_pp.so متحضّر ومش في الحزمة (التطبيق بيشغّله قبل libffmpeg.so)")

    # ---- البايتات: اسم موجود مش دليل إن اللي جوّه هو اللي اتبني. الـstrip
    # بيغيّر الحجم، فالمقارنة مع stripped_native_libs هي الدقيقة (بايت)،
    # ومع merged_native_libs بنقارن البصمة اللي بتفضل بعد الـstrip.
    integrity_names = {name for name in (set(manifest_names) | {LIBCXX}) if name in blobs}
    if args.stripped_dir:
        compare_with_dir(blobs, integrity_names, args.stripped_dir, "stripped_native_libs", problems)
    if args.merged_dir:
        compare_with_dir(blobs, integrity_names, args.merged_dir, "merged_native_libs", problems)
    if not args.stripped_dir and not args.merged_dir:
        print("  للمعلومة: مفيش مجلد مقارنة بايتات (--stripped-dir/--merged-dir)")

    # ---- الحمولات المضغوطة: أهم مكتبات التطبيق جوّاها، وفحص سطح الحزمة
    # كان بيتخطاها.
    # اللي مكتباتنا بتطلبه: البذور اللي بيفتح منها فحص الحمولة سؤال
    # «المكتبة دي بتتحمّل فعلًا؟». مكتبات الـAAR اللي مش من التحضير مابتتحسبش
    # (التطبيق مابيشغّلهاش)، زي ما هي معلومة مش خطأ في الفحص اللي فوق.
    ours_needs = {
        needed
        for name, blob in blobs.items()
        if name in ours and blob[:4] == ELF_MAGIC
        for needed in elf_needed(blob)
    }
    payload_problems(apk, present, problems, frozenset(ours_needs))

    # ---- مانيفست الحزمة: extractNativeLibs=true شرط تشغيل ffmpeg من
    # nativeLibraryDir بعد التثبيت.
    manifest_problems = manifest_attribute_problems(apk, args.aapt2)
    if not args.aapt2:
        print("  للمعلومة: فحص extractNativeLibs اتخطى (مفيش --aapt2)")
    problems.extend(manifest_problems)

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
        print(f"عدد المشاكل: {len(problems)}")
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
