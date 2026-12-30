import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/app_config.dart';
import '../models/risk_models.dart';

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}

/// Çıkarım servisinin REST uçları.
class ApiClient {
  ApiClient(this.config);

  final AppConfig config;

  /// Sunucu ve modelin hazır olup olmadığını döner.
  Future<Map<String, dynamic>> health() async {
    try {
      final res = await http
          .get(config.httpUri('/health'), headers: config.authHeaders)
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        throw ApiException('Sunucu yanıtı: ${res.statusCode}');
      }
      return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (e) {
      throw ApiException('Sunucuya ulaşılamadı: $e');
    }
  }

  /// Kayıtlı bir ses dosyasını analiz eder.
  Future<FileAnalysis> analyzeFile(String path, {String? filename}) async {
    final req = http.MultipartRequest('POST', config.httpUri('/v1/analyze'))
      ..headers.addAll(config.authHeaders)
      ..files.add(await http.MultipartFile.fromPath('file', path,
          filename: filename));
    try {
      final streamed = await req.send().timeout(const Duration(minutes: 3));
      final body = await streamed.stream.bytesToString();
      if (streamed.statusCode != 200) {
        throw ApiException('Analiz başarısız (${streamed.statusCode}): $body');
      }
      return FileAnalysis.fromJson(jsonDecode(body) as Map<String, dynamic>);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Analiz sırasında hata: $e');
    }
  }

  /// Ses ve onun Türkçe dökümünü ayrı modellerle birlikte değerlendirir.
  Future<MultimodalAnalysis> analyzeMultimodal(
    String path,
    {
    String? transcript,
    String? filename,
  }) async {
    final req = http.MultipartRequest(
      'POST',
      config.httpUri('/v1/analyze/multimodal'),
    )
      ..headers.addAll(config.authHeaders)
      ..files.add(await http.MultipartFile.fromPath(
        'file',
        path,
        filename: filename,
      ));
    if (transcript != null && transcript.trim().isNotEmpty) {
      req.fields['transcript'] = transcript.trim();
    }
    try {
      final streamed = await req.send().timeout(const Duration(minutes: 5));
      final body = await streamed.stream.bytesToString();
      if (streamed.statusCode != 200) {
        throw ApiException('Çoklu analiz başarısız (${streamed.statusCode}): $body');
      }
      return MultimodalAnalysis.fromJson(
        jsonDecode(body) as Map<String, dynamic>,
        filename: filename ?? 'ses',
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Çoklu analiz sırasında hata: $e');
    }
  }

  /// Yalnızca konuşma dökümündeki dolandırıcılık içeriğini puanlar.
  Future<FraudTextAnalysis> analyzeTranscript(String transcript) async {
    final req = http.MultipartRequest(
      'POST',
      config.httpUri('/v1/analyze/transcript'),
    )
      ..headers.addAll(config.authHeaders)
      ..fields['text'] = transcript;
    try {
      final streamed = await req.send().timeout(const Duration(seconds: 45));
      final body = await streamed.stream.bytesToString();
      if (streamed.statusCode != 200) {
        throw ApiException('Metin analizi başarısız (${streamed.statusCode}): $body');
      }
      return FraudTextAnalysis.fromJson(
        jsonDecode(body) as Map<String, dynamic>,
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Metin analizi sırasında hata: $e');
    }
  }

  /// Yeni bir görüşme oturumu açar (WebSocket kullanılamazsa yedek yol).
  Future<String> createSession({String? label}) async {
    final res = await http.post(
      config.httpUri('/v1/sessions'),
      headers: {...config.authHeaders, 'Content-Type': 'application/json'},
      body: jsonEncode({'label': label}),
    );
    if (res.statusCode != 200) {
      throw ApiException('Oturum açılamadı (${res.statusCode})');
    }
    return (jsonDecode(res.body) as Map<String, dynamic>)['session_id'] as String;
  }

  Future<Map<String, dynamic>> endSession(String sessionId) async {
    final res = await http.post(
      config.httpUri('/v1/sessions/$sessionId/end'),
      headers: config.authHeaders,
    );
    if (res.statusCode != 200) {
      throw ApiException('Oturum kapatılamadı (${res.statusCode})');
    }
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  }
}
