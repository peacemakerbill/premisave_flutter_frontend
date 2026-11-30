import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../models/ai_models.dart';
import '../models/json_utils.dart';
import 'envelope.dart';

/// The Premisave AI service. The agent acts as the signed in person, so this client carries the same sign in as the
/// other services. Administrators also reach the provider and key settings through it.
class AiRepository {
  AiRepository(this._api);

  final ApiClient _api;

  Future<AiStatus> status() async => AiStatus(unwrapMap(await _api.get('/api/ai/status')));

  Future<List<AiConversation>> conversations({bool archived = false, String? query}) async {
    final body = await _api.get('/api/ai/conversations', query: <String, dynamic>{
      'archived': archived,
      if (query != null && query.trim().isNotEmpty) 'query': query.trim(),
      'limit': 100,
    });
    return unwrapList(body).map(AiConversation.new).toList();
  }

  Future<AiConversation> createConversation([String? title]) async =>
      AiConversation(unwrapMap(await _api.post('/api/ai/conversations', body: <String, dynamic>{if (title != null) 'title': title})));

  Future<AiConversation> editConversation(String id, {String? title, bool? pinned, bool? archived}) async {
    final body = await _api.patch('/api/ai/conversations/${Uri.encodeComponent(id)}', body: <String, dynamic>{
      if (title != null) 'title': title,
      if (pinned != null) 'pinned': pinned,
      if (archived != null) 'archived': archived,
    });
    return AiConversation(unwrapMap(body));
  }

  Future<void> deleteConversation(String id) async {
    await _api.delete('/api/ai/conversations/${Uri.encodeComponent(id)}');
  }

  /// The messages of a chat. With [since] (the serverTime of the last answer) only what changed after it.
  Future<AiMessagePage> messages(String id, {String? since}) async {
    final body = await _api.get('/api/ai/conversations/${Uri.encodeComponent(id)}/messages', query: <String, dynamic>{if (since != null) 'since': since});
    return AiMessagePage(unwrapMap(body));
  }

  /// Sends a message. Leave [conversationId] empty to start a new chat. The agent answers in the background, so follow
  /// the chat with [messages].
  Future<({AiConversation conversation, AiMessage message})> send({
    String? conversationId,
    required String text,
    List<String> attachmentIds = const <String>[],
    List<AiMention> mentions = const <AiMention>[],
    String? timezone,
  }) async {
    final body = await _api.post(
      '/api/ai/chat',
      body: <String, dynamic>{
        if (conversationId != null) 'conversationId': conversationId,
        'text': text,
        'attachmentIds': attachmentIds,
        'mentions': mentions.map((m) => m.toJson()).toList(),
      },
      headers: timezone == null ? null : <String, dynamic>{'X-Timezone': timezone},
    );
    final m = unwrapMap(body);
    return (conversation: AiConversation(asMap(m['conversation'])), message: AiMessage(asMap(m['message'])));
  }

  /// Answers the actions the agent asked about. Each id maps to true (go ahead) or false (do not).
  Future<void> decide(String conversationId, String messageId, Map<String, bool> decisions) async {
    await _api.post(
      '/api/ai/conversations/${Uri.encodeComponent(conversationId)}/messages/${Uri.encodeComponent(messageId)}/decisions',
      body: <String, dynamic>{'decisions': decisions},
    );
  }

  Future<void> stop(String conversationId) async {
    await _api.post('/api/ai/conversations/${Uri.encodeComponent(conversationId)}/stop');
  }

  Future<void> regenerate(String conversationId) async {
    await _api.post('/api/ai/conversations/${Uri.encodeComponent(conversationId)}/regenerate');
  }

  /// Changes a message of the person and asks again. Everything after it is dropped, so reload the chat afterwards.
  Future<void> editMessage(String conversationId, String messageId, String text) async {
    await _api.put(
      '/api/ai/conversations/${Uri.encodeComponent(conversationId)}/messages/${Uri.encodeComponent(messageId)}',
      body: <String, dynamic>{'text': text},
    );
  }

  /// [value] is UP, DOWN or empty to take it back.
  Future<void> feedback(String conversationId, String messageId, String value) async {
    await _api.put(
      '/api/ai/conversations/${Uri.encodeComponent(conversationId)}/messages/${Uri.encodeComponent(messageId)}/feedback',
      body: <String, dynamic>{'value': value},
    );
  }

  Future<AiAttachment> upload({required List<int> bytes, required String fileName}) async {
    final form = FormData.fromMap(<String, dynamic>{'file': MultipartFile.fromBytes(bytes, filename: fileName)});
    return AiAttachment(unwrapMap(await _api.upload('/api/ai/attachments', form)));
  }

  Future<List<AiMention>> suggestMentions(String query) async {
    final body = await _api.get('/api/ai/mentions', query: <String, dynamic>{'query': query});
    return unwrapList(body).map(AiMention.fromJson).toList();
  }

  Future<List<AiReport>> reports() async => unwrapList(await _api.get('/api/ai/reports')).map(AiReport.new).toList();

  Future<AiReport> report(String id) async => AiReport(unwrapMap(await _api.get('/api/ai/reports/${Uri.encodeComponent(id)}')));

  Future<void> deleteReport(String id) async {
    await _api.delete('/api/ai/reports/${Uri.encodeComponent(id)}');
  }

  // Administrators.

  Future<List<AiSetting>> settings() async => unwrapList(await _api.get('/admin/ai/settings')).map(AiSetting.new).toList();

  Future<AiSetting> saveSetting(String key, String value) async =>
      AiSetting(unwrapMap(await _api.put('/admin/ai/settings/${Uri.encodeComponent(key)}', body: <String, dynamic>{'value': value})));

  /// Goes back to the value from .env.
  Future<AiSetting> resetSetting(String key) async => AiSetting(unwrapMap(await _api.delete('/admin/ai/settings/${Uri.encodeComponent(key)}')));

  /// Sends one short message to the provider to see whether the key works. A key typed here is tried without being saved.
  Future<AiProbe> test(String provider, {String? apiKey, String? model}) async {
    final body = await _api.post('/admin/ai/test', body: <String, dynamic>{
      'provider': provider,
      if (apiKey != null && apiKey.trim().isNotEmpty) 'apiKey': apiKey.trim(),
      if (model != null && model.trim().isNotEmpty) 'model': model.trim(),
    });
    return AiProbe(unwrapMap(body));
  }

  /// The models a key can use, to fill the model box.
  Future<List<String>> models(String provider, {String? apiKey}) async {
    final body = await _api.post('/admin/ai/models', body: <String, dynamic>{
      'provider': provider,
      if (apiKey != null && apiKey.trim().isNotEmpty) 'apiKey': apiKey.trim(),
    });
    final m = unwrapMap(body);
    final err = str(m['error']);
    final list = stringList(m['models']);
    if (list.isEmpty && err != null) throw Exception(err);
    return list;
  }
}
