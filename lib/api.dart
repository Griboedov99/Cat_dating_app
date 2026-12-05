import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:http/http.dart' as http;

class Failure implements Exception {
  final String message;
  const Failure(this.message);
}

class Breed {
  final String name, description, origin;
  final Map<String, String> facts;
  const Breed(this.name, this.description, this.origin, this.facts);

  static Breed? parse(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    String field(String k) =>
        value[k] is String ? (value[k] as String).trim() : '';
    if (field('name').isEmpty) return null;
    const labels = {
      'temperament': 'Характер',
      'life_span': 'Продолжительность жизни, лет',
      'weight': 'Вес',
      'height': 'Рост',
      'breed_group': 'Группа',
      'history': 'История породы',
      'bred_for': 'Назначение',
      'perfect_for': 'Кому подходит',
      'country_code': 'Код страны',
      'country_codes': 'Коды стран',
      'affection_level': 'Ласковость',
      'energy_level': 'Активность',
      'intelligence': 'Интеллект',
      'adaptability': 'Адаптивность',
      'child_friendly': 'Отношение к детям',
      'dog_friendly': 'Отношение к собакам',
      'social_needs': 'Общительность',
      'grooming': 'Уход',
      'shedding_level': 'Линька',
      'health_issues': 'Риск заболеваний',
      'vocalisation': 'Разговорчивость',
      'alt_names': 'Другие названия',
      'wikipedia_url': 'Википедия',
      'stranger_friendly': 'Отношение к незнакомцам',
      'tagline': 'Особенность',
    };
    final facts = <String, String>{};
    for (final k in {...labels.keys, ...value.keys}) {
      if ([
        'name',
        'description',
        'origin',
        'image',
        'reference_image_id',
        'species_id',
        'id',
      ].contains(k)) {
        continue;
      }
      final v = value[k];
      final s =
          v is Map && (k == 'weight' || k == 'height') && v['metric'] != null
          ? '${v['metric']} ${k == 'weight' ? 'кг' : 'см'}'
          : v?.toString().trim() ?? '';
      if (s.isNotEmpty) facts[labels[k] ?? k.replaceAll('_', ' ')] = s;
    }
    return Breed(field('name'), field('description'), field('origin'), facts);
  }
}

typedef Cat = ({Breed breed, Uint8List photo, String url});

class CatApi {
  final http.Client client;
  String key = const String.fromEnvironment('CAT_API_KEY');
  static const base = String.fromEnvironment(
    'CAT_API_BASE_URL',
    defaultValue: 'https://api.thecatapi.com/v1',
  );
  final Duration timeout;
  CatApi(this.client, {this.timeout = const Duration(seconds: 15)});

  Future<Uint8List> _get(String address, {bool api = false}) async {
    final uri = Uri.tryParse(address);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const Failure('Нужен корректный адрес HTTPS.');
    }
    final request = http.Request('GET', uri)..followRedirects = false;
    if (api && key.trim().isNotEmpty) request.headers['x-api-key'] = key.trim();
    final response = await client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(timeout);
    final status = response.statusCode;
    if (api && (status == 401 || status == 403)) {
      throw const Failure(
        'Нет доступа. Укажите или замените ключ TheCatAPI через значок ключа.',
      );
    }
    if (status == 429) {
      throw const Failure('Слишком много запросов. Попробуйте чуть позже.');
    }
    if (status != 200) {
      throw Failure('Сервис вернул ошибку $status. Попробуйте ещё раз.');
    }
    return response.bodyBytes;
  }

  Future<List<dynamic>> _list(String path) async {
    final bytes = await _get(
      '${base.replaceFirst(RegExp(r'/+$'), '')}/$path',
      api: true,
    );
    final value = jsonDecode(utf8.decode(bytes));
    if (value is! List || value.isEmpty) {
      throw const Failure('Сервис не прислал данных. Попробуйте ещё раз.');
    }
    return value;
  }

  Future<List<Breed>> breeds() async {
    final rows = (await _list('breeds'))
        .map(Breed.parse)
        .whereType<Breed>()
        .toList();
    if (rows.isEmpty) throw const Failure('Не удалось найти породы.');
    return rows..sort((a, b) => a.name.compareTo(b.name));
  }

  Future<Cat> next(String? previous) async {
    final rows = await _list('images/search?has_breeds=1&limit=4');
    for (final row in rows) {
      if (row is! Map || row['breeds'] is! List || row['url'] is! String) {
        continue;
      }
      final url = row['url'] as String;
      if (url == previous) continue;
      final breed = (row['breeds'] as List)
          .map(Breed.parse)
          .whereType<Breed>()
          .firstOrNull;
      if (breed == null) continue;
      final photo = await _get(url);
      try {
        final codec = await ui.instantiateImageCodec(photo, targetWidth: 48);
        try {
          (await codec.getNextFrame()).image.dispose();
        } finally {
          codec.dispose();
        }
      } on Exception {
        throw const Failure('Фото повреждено. Загрузите другого кота.');
      }
      return (breed: breed, photo: photo, url: url);
    }
    if (key.trim().isEmpty) {
      throw const Failure(
        'Нет фото с породой. Укажите ключ TheCatAPI через значок ключа.',
      );
    }
    throw const Failure(
      'Нет нового фото с указанной породой. Попробуйте ещё раз.',
    );
  }
}

String explain(Object error) => switch (error) {
  Failure f => f.message,
  TimeoutException() => 'Сервис долго не отвечает. Повторите запрос.',
  FormatException() => 'Сервис прислал данные в неожиданном формате.',
  _ => 'Не удалось загрузить данные. Проверьте подключение к сети.',
};
