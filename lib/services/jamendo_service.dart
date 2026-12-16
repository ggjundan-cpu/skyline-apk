import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/track_model.dart';

class JamendoService {
  const JamendoService();

  Future<List<TrackModel>> searchTracks(String query, {int limit = 20}) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final uri = Uri.parse('${ApiConfig.baseUrl}/api/tools/music/search')
        .replace(queryParameters: {'q': q});
    final res = await http.get(uri).timeout(const Duration(seconds: 45));
    if (res.statusCode >= 400) {
      throw Exception('Music API HTTP ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body);
    if (decoded is! Map || decoded['success'] != true) {
      throw Exception((decoded is Map ? decoded['error'] : null) ?? 'Music API gagal');
    }
    final list = (decoded['tracks'] as List? ?? const []).cast<Map>();
    return list.map((e) => TrackModel.fromApi(Map<String, dynamic>.from(e))).take(limit).toList();
  }

  Future<List<TrackModel>> popularTracks({int limit = 15}) {
    return searchTracks('lagu populer indonesia', limit: limit);
  }

  Future<String> fetchAudioUrl(String videoId) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/api/tools/music/stream')
        .replace(queryParameters: {'id': videoId});
    final res = await http.get(uri).timeout(const Duration(seconds: 60));
    if (res.statusCode >= 400) {
      throw Exception('Audio API HTTP ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body);
    if (decoded is! Map || decoded['success'] != true) {
      throw Exception((decoded is Map ? decoded['error'] : null) ?? 'Audio gagal');
    }
    return decoded['audioUrl']?.toString() ?? '';
  }
}
