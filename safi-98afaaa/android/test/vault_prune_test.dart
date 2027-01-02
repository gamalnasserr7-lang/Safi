import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/vault_prune.dart';

DownloadItem _item(String id, {String? path, bool inVault = true}) {
  final item = DownloadItem(
    id: id,
    title: 'ملف $id',
    label: '720p',
    phase: DownloadPhase.done,
    url: 'https://youtu.be/$id',
    savedPath: path,
  );
  item.inVault = inVault;
  return item;
}

void main() {
  test('ملف اتمسح من الجهاز: الصف بيتشال من الخزنة', () async {
    final items = <DownloadItem>[
      _item('gone', path: '/data/user/0/app/files/vault/a.mp4'),
    ];
    final gone = await missingVaultItems(
      items,
      exists: (path) async => false,
    );
    expect(gone.map((item) => item.id), <String>['gone']);
  });

  test('ملف موجود: الصف بيفضل زي ما هو', () async {
    final items = <DownloadItem>[
      _item('here', path: '/data/user/0/app/files/vault/b.mp4'),
    ];
    var checked = '';
    final gone = await missingVaultItems(
      items,
      exists: (path) async {
        checked = path;
        return true;
      },
    );
    expect(gone, isEmpty);
    // الفحص بيحصل على مسار الملف نفسه، مش على حاجة تانية.
    expect(checked, '/data/user/0/app/files/vault/b.mp4');
  });

  test('مسار فاضي: مش متأكدين، والصف بيفضل', () async {
    final items = <DownloadItem>[_item('nopath')];
    final gone = await missingVaultItems(
      items,
      exists: (path) async => false,
    );
    expect(gone, isEmpty);
  });

  test('الفحص بيرمي استثناء: الصف بيفضل، مفيش حذف بالشك', () async {
    final items = <DownloadItem>[
      _item('locked', path: '/data/user/0/app/files/vault/c.mp4'),
    ];
    final gone = await missingVaultItems(
      items,
      exists: (path) async => throw StateError('مش مقروء'),
    );
    expect(gone, isEmpty);
  });

  test('الصفوف اللي مش في الخزنة مابتتفحصش أصلاً', () async {
    final items = <DownloadItem>[
      _item('library', path: '/storage/emulated/0/Movies/Safi/d.mp4', inVault: false),
    ];
    var calls = 0;
    final gone = await missingVaultItems(
      items,
      exists: (path) async {
        calls++;
        return false;
      },
    );
    expect(gone, isEmpty);
    expect(calls, 0);
  });

  test('الصفوف اللي مش موجودة بتترجّع للتعليم، مش للحذف', () async {
    // القرار: الصف بيفضل في السجل ويتعلّم، والحذف مش من صلاحية الفحص.
    final items = <DownloadItem>[_item('gone', path: '/vault/gone.mp4')];
    final gone = await missingVaultItems(items, exists: (path) async => false);
    expect(gone.single.id, 'gone');
    expect(items.length, 1, reason: 'السجل مايتلمسش');
  });

  test('خليط: اللي اتمسح بيتشال واللي موجود بيفضل', () async {
    final items = <DownloadItem>[
      _item('a', path: '/vault/a.mp4'),
      _item('b', path: '/vault/b.mp4'),
      _item('c', path: '/vault/c.mp4'),
    ];
    final gone = await missingVaultItems(
      items,
      exists: (path) async => path == '/vault/b.mp4',
    );
    expect(gone.map((item) => item.id), <String>['a', 'c']);
  });
}
