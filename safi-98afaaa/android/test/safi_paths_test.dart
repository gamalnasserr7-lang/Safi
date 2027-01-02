import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/safi_paths.dart';

/// «شيل مجلد الترجمات وخليه اسمه مجلد صافي ... في كل فولدرات التطبيق
/// بشكل منظم» — كل ملفات التطبيق بقت تحت مجلد واحد، والمسارات القديمة
/// بتتصلّح بدل ما الملفات تبان مفقودة.
void main() {
  test('المجلدات القديمة بتروح لمجلد صافي بالترتيب الصح', () {
    expect(
      migrateSafiPath('/storage/emulated/0/Movies/Safi/درس.mp4'),
      '/storage/emulated/0/Safi/فيديو/درس.mp4',
    );
    expect(
      migrateSafiPath('/storage/emulated/0/Music/Safi/درس.m4a'),
      '/storage/emulated/0/Safi/صوت/درس.m4a',
    );
    expect(
      migrateSafiPath('/storage/emulated/0/Download/مجلد الترجمات/درس.pdf'),
      '/storage/emulated/0/Safi/ترجمات/درس.pdf',
    );
    expect(
      migrateSafiPath('/storage/emulated/0/Download/Safi/درس.srt'),
      '/storage/emulated/0/Safi/ترجمات/درس.srt',
    );
    expect(
      migrateSafiPath('/storage/emulated/0/Documents/Safi/الترجمات/درس.txt'),
      '/storage/emulated/0/Safi/ترجمات/درس.txt',
    );
  });

  test('المسار اللي مش من مجلدات قديمة مايتغيّرش', () {
    expect(
      migrateSafiPath('/storage/emulated/0/Safi/فيديو/درس.mp4'),
      '/storage/emulated/0/Safi/فيديو/درس.mp4',
    );
    expect(
      migrateSafiPath('/storage/emulated/0/DCIM/Camera/صورة.jpg'),
      '/storage/emulated/0/DCIM/Camera/صورة.jpg',
    );
    expect(migrateSafiPath(''), '');
  });

  test('خريطة النقل من أندرويد بتغلب التخمين', () {
    // الملف ده مارضيش ينتقل، فمساره فضل زي ما هو، والخريطة فيها مسار تاني.
    final moved = <String, String>{
      '/storage/emulated/0/Movies/Safi/قديم.mp4':
          '/storage/emulated/0/Safi/فيديو/قديم.mp4',
    };
    expect(
      applyMovedPath('/storage/emulated/0/Movies/Safi/قديم.mp4', moved),
      '/storage/emulated/0/Safi/فيديو/قديم.mp4',
    );
    // ملف مش في الخريطة: بيتصلّح بالمجلد بس لو لسه من مجلد قديم.
    expect(
      applyMovedPath('/storage/emulated/0/Movies/Safi/تاني.mp4', moved),
      '/storage/emulated/0/Safi/فيديو/تاني.mp4',
    );
  });
}
