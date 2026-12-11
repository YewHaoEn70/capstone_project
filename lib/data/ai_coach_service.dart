import 'package:supabase_flutter/supabase_flutter.dart';

/// Requests purchase advice using the calculated financial facts.
class AiCoachService {
  static Future<String> explain(Map<String, dynamic> payload) async {
    try {
      final res = await Supabase.instance.client.functions
          .invoke('coach', body: payload)
          .timeout(const Duration(seconds: 45));
      final data = res.data;
      if (data is Map && data['ok'] == true) {
        final comment = data['comment'];
        final question = data['question'];
        if (comment is String && comment.trim().isNotEmpty) {
          // Earlier coach deployments returned a separate follow-up question.
          return [comment.trim(), if (question is String && question.trim().isNotEmpty) question.trim()].join('\n\n');
        }
      }
      final msg = data is Map && data['error'] is String
          ? data['error'] as String
          : 'No comment is available right now.';
      throw Exception(msg);
    } on FunctionException catch (e) {
      final d = e.details;
      throw Exception(d is Map && d['error'] is String
          ? d['error'] as String
          : 'The AI is unavailable right now.');
    }
  }
}