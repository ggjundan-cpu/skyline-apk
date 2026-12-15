// Router AI OpenAI-compatible (bangunweb).
// Model default: bw-swift — support tools/function calling + vision + streaming.
class GeminiConfig {
  static const String apiKey = 'bwr_live_vq6m5i0zh4wq90rmmswjo01cljkhm0hwyjyl1zus';
  static const String model = 'bw-swift';
  static const String baseUrl = 'https://router.bangunweb.com/v1';

  static Uri get endpoint => Uri.parse('$baseUrl/chat/completions');
}
