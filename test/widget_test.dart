import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kototinder/api.dart';
import 'package:kototinder/main.dart';
import 'package:material_ui/material_ui.dart';

const breed = Breed(
  'Abyssinian',
  'An active, curious and affectionate companion.',
  'Egypt',
  {
    'Характер': 'Active, Energetic, Independent',
    'Продолжительность жизни, лет': '14 – 15',
    'Вес': '3 – 5 кг',
  },
);

class Fixture extends CatApi {
  Fixture(this.bytes) : super(http.Client());
  final Uint8List bytes;
  int calls = 0, lists = 0;
  bool fail = false;
  @override
  Future<Cat> next(String? previous) async {
    calls++;
    if (fail) throw const Failure('Проверьте подключение к сети.');
    return (breed: breed, photo: bytes, url: '$calls');
  }

  @override
  Future<List<Breed>> breeds() async {
    lists++;
    return [breed];
  }
}

void main() {
  test(
    'API sends the key only to the API and decodes a matching photo',
    () async {
      final bytes = File('android/app/src/main/res/mipmap-mdpi/ic_launcher.png')
          .readAsBytesSync();
      bool broken = false;
      final api = CatApi(
        MockClient((request) async {
          if (request.url.host == 'photo.example') {
            expect(request.headers.containsKey('x-api-key'), isFalse);
            return http.Response.bytes(broken ? [1, 2, 3] : bytes, 200);
          }
          expect(request.headers['x-api-key'], 'test');
          expect(request.url.queryParameters['has_breeds'], '1');
          return http.Response(
            '[{"url":"https://photo.example/a","breeds":[{"name":"Aby","weight":{"metric":"3-5"}}]}]',
            200,
          );
        }),
      )..key = 'test';
      final card = await api.next(null);
      expect(card.breed.facts['Вес'], '3-5 кг');
      expect(card.photo, bytes);
      broken = true;
      await expectLater(api.next(null), throwsA(isA<Failure>()));
    },
  );
  testWidgets('leaving during a failed request is safe', (t) async {
    final pending = Completer<http.Response>();
    await t.pumpWidget(Kotiki(api: CatApi(MockClient((_) => pending.future))));
    await t.pumpWidget(const SizedBox());
    pending.completeError(const SocketException('offline'));
    await t.pump();
    expect(t.takeException(), isNull);
  });
  test('HTTP, empty catalog and invalid JSON', () async {
    for (final r in [
      http.Response('', 403),
      http.Response('', 500),
      http.Response('[]', 200),
      http.Response('bad', 200),
    ]) {
      final api = CatApi(MockClient((_) async => r));
      await expectLater(
        api.breeds(),
        throwsA(anyOf(isA<Failure>(), isA<FormatException>())),
      );
    }
  });
  test('timeout and missing breed', () async {
    await expectLater(
      CatApi(
        MockClient((_) => Completer<http.Response>().future),
        timeout: const Duration(milliseconds: 10),
      ).breeds(),
      throwsA(isA<TimeoutException>()),
    );
    await expectLater(
      CatApi(MockClient((_) async => http.Response('[{"breeds":[]}]', 200)))
          .next(null),
      throwsA(isA<Failure>()),
    );
  });
  testWidgets('narrow screen, double tap, retry, details, tabs and swipes', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final api = Fixture(
      File('android/app/src/main/res/mipmap-mdpi/ic_launcher.png')
          .readAsBytesSync(),
    );
    Finder id(String key) => find.byKey(ValueKey(key));
    await t.pumpWidget(Kotiki(api: api));
    await t.pumpAndSettle();
    api.fail = true;
    await t.tap(id('like_button'));
    await t.tap(id('like_button'));
    await t.pumpAndSettle();
    expect(api.calls, 2);
    expect(find.text('1'), findsOneWidget);
    api.fail = false;
    await t.tap(id('retry_button'));
    await t.pumpAndSettle();
    await t.tap(id('cat_card'));
    await t.pumpAndSettle();
    expect(find.text(breed.description), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(api.calls, 3);
    await t.tap(find.text('Породы'));
    await t.pumpAndSettle();
    await t.tap(find.text(breed.name));
    await t.pumpAndSettle();
    expect(find.text(breed.description), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('Коты'));
    await t.pumpAndSettle();
    for (final dx in [280.0, -280.0]) {
      await t.drag(id('cat_card'), Offset(dx, 0));
      await t.pumpAndSettle();
    }
    await t.tap(id('dislike_button'));
    await t.pumpAndSettle();
    expect(api.calls, 6);
    expect(find.text('2'), findsOneWidget);
    expect(api.lists, 1);
  });
}
