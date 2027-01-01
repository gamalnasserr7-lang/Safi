import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/subtitles.dart';

SubtitleTrack _track(String code, {String? url, bool auto = false}) {
  return SubtitleTrack(
    code: code,
    name: code,
    auto: auto,
    url: url,
  );
}

void main() {
  test('إحدى عشرة لغة بتفضل إحدى عشر صف', () {
    // الحالة اللي المستخدم شافها: المحرك رجّع ١١ لغة، وواحدة بس ظهرت.
    // تراكات المحرك مابيكونش معاها رابط، والفلتر كان بيشيلها كلها.
    final tracks = <SubtitleTrack>[
      _track('ar', url: 'https://x/ar'),
      _track('en'),
      _track('fr'),
      _track('de'),
      _track('es'),
      _track('tr'),
      _track('ru'),
      _track('hi'),
      _track('id'),
      _track('pt'),
      _track('ja'),
    ];
    final shown = pickerSubtitleTracks(tracks);
    expect(shown.length, 11);
    // القابلة للعرض الأول، والباقي بعدها، ومفيش صف ضايع.
    expect(shown.first.code, 'ar');
    expect(shown.map((t) => t.code).toSet().length, 11);
  });

  test('نفس اللغة بمنطقتين مختلفتين تركتين مش تركة واحدة', () {
    final tracks = <SubtitleTrack>[
      _track('ar'),
      _track('ar-EG'),
      _track('ar-SA'),
    ];
    final shown = pickerSubtitleTracks(tracks);
    expect(shown.length, 3);
    expect(shown.map((t) => t.id).toList(), <String>['ar', 'ar-EG', 'ar-SA']);
  });

  test('الدردشة الحية بتتشال، والباقي بيفضل', () {
    final tracks = <SubtitleTrack>[
      _track('live_chat'),
      _track('ar'),
      _track('en'),
    ];
    final shown = pickerSubtitleTracks(tracks);
    expect(shown.map((t) => t.code).toList(), <String>['ar', 'en']);
  });

  test('سطر التقرير بيقول الأرقام قبل الفلتر وبعده', () {
    final tracks = <SubtitleTrack>[
      _track('live_chat'),
      _track('ar', url: 'https://x/ar'),
      _track('en'),
      _track('fr'),
    ];
    final trace = subtitleListTrace(tracks);
    expect(trace['tracks'], '4');
    expect(trace['playable'], '1');
    expect(trace['shown'], '3');
    expect(trace['dropped_live'], '1');
    expect(trace['deduped'], '0');
  });

  test('الترجمة المطلوبة لنفس اللغة صف مستقل عن الأصل', () {
    final tracks = <SubtitleTrack>[
      _track('en', url: 'https://x/en'),
      const SubtitleTrack(
        code: 'en',
        name: 'en',
        url: 'https://x/en',
        translatable: true,
        translateTo: 'ar',
      ),
    ];
    final shown = pickerSubtitleTracks(tracks);
    expect(shown.length, 2);
  });
}
