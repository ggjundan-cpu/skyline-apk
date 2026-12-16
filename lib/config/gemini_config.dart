import 'api_config.dart';

class GeminiConfig {
  static const String model = 'bw-swift';
  static Uri get endpoint => Uri.parse('${ApiConfig.baseUrl}/api/ai-chat');
  static const String apiKey = '';
  static const String baseUrl = '';
}
