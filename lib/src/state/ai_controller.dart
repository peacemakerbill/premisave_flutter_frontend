import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../data/models/ai_models.dart';
import '../data/repositories/ai_repository.dart';
import 'providers.dart';

class AiChatState {
  const AiChatState({
    this.status,
    this.statusError,
    this.conversations = const <AiConversation>[],
    this.loadingList = true,
    this.listError,
    this.showArchived = false,
    this.currentId,
    this.current,
    this.messages = const <AiMessage>[],
    this.loadingChat = false,
    this.chatError,
    this.sending = false,
    this.deciding = const <String>{},
  });

  final AiStatus? status;
  final Object? statusError;
  final List<AiConversation> conversations;
  final bool loadingList;
  final Object? listError;
  final bool showArchived;

  /// The chat that is open, or null for a new chat that has no message yet.
  final String? currentId;
  final AiConversation? current;
  final List<AiMessage> messages;
  final bool loadingChat;
  final Object? chatError;
  final bool sending;

  /// Messages whose approval answer is on its way.
  final Set<String> deciding;

  bool get busy => sending || (current?.busy ?? false);

  List<AiMessage> get shown => messages.where((m) => m.shown).toList();

  AiChatState copyWith({
    AiStatus? status,
    Object? statusError,
    bool clearStatusError = false,
    List<AiConversation>? conversations,
    bool? loadingList,
    Object? listError,
    bool clearListError = false,
    bool? showArchived,
    String? currentId,
    bool clearCurrent = false,
    AiConversation? current,
    List<AiMessage>? messages,
    bool? loadingChat,
    Object? chatError,
    bool clearChatError = false,
    bool? sending,
    Set<String>? deciding,
  }) {
    return AiChatState(
      status: status ?? this.status,
      statusError: clearStatusError ? null : (statusError ?? this.statusError),
      conversations: conversations ?? this.conversations,
      loadingList: loadingList ?? this.loadingList,
      listError: clearListError ? null : (listError ?? this.listError),
      showArchived: showArchived ?? this.showArchived,
      currentId: clearCurrent ? null : (currentId ?? this.currentId),
      current: clearCurrent ? null : (current ?? this.current),
      messages: messages ?? this.messages,
      loadingChat: loadingChat ?? this.loadingChat,
      chatError: clearChatError ? null : (chatError ?? this.chatError),
      sending: sending ?? this.sending,
      deciding: deciding ?? this.deciding,
    );
  }
}

/// Runs the Premisave AI chat. The agent works on the server, so while a chat is running or waiting for an answer this asks
/// for what changed every second or so, and stops when the chat is quiet.
class AiChatController extends AutoDisposeFamilyNotifier<AiChatState, bool> {
  Timer? _poll;
  String? _since;
  bool _alive = true;
  bool _polling = false;

  @override
  AiChatState build(bool developer) {
    _alive = true;
    ref.onDispose(() {
      _alive = false;
      _poll?.cancel();
    });
    Future<void>.microtask(start);
    return const AiChatState();
  }

  /// True in the developer portal, where the developer token signs in.
  bool get _developer => arg;

  AiRepository get _repo => ref.read(aiRepositoryForProvider(_developer));

  void _set(AiChatState next) {
    if (_alive) state = next;
  }

  Future<void> start() async {
    await Future.wait(<Future<void>>[loadStatus(), loadList()]);
  }

  Future<void> loadStatus() async {
    try {
      final s = await _repo.status();
      _set(state.copyWith(status: s, clearStatusError: true));
    } catch (e) {
      _set(state.copyWith(statusError: e));
    }
  }

  Future<void> loadList() async {
    try {
      final list = await _repo.conversations(archived: state.showArchived);
      _set(state.copyWith(conversations: list, loadingList: false, clearListError: true));
    } catch (e) {
      _set(state.copyWith(loadingList: false, listError: e));
    }
  }

  Future<void> setShowArchived(bool value) async {
    _set(state.copyWith(showArchived: value, loadingList: true));
    await loadList();
  }

  /// A fresh chat. It is created on the server with the first message.
  void newChat() {
    _poll?.cancel();
    _since = null;
    _set(state.copyWith(clearCurrent: true, messages: const <AiMessage>[], clearChatError: true, loadingChat: false, sending: false));
  }

  Future<void> open(String id) async {
    if (state.currentId == id && !state.loadingChat) return;
    _poll?.cancel();
    _since = null;
    _set(state.copyWith(currentId: id, messages: const <AiMessage>[], loadingChat: true, clearChatError: true));
    await reload();
  }

  /// Reads the whole chat again. Used after edits and answers, which can remove later messages, so a poll cannot follow them.
  Future<void> reload() async {
    final id = state.currentId;
    if (id == null) return;
    try {
      final page = await _repo.messages(id);
      if (!_alive || state.currentId != id) return;
      _since = page.serverTime;
      _set(state.copyWith(current: page.conversation, messages: page.messages, loadingChat: false, clearChatError: true));
      _schedule();
    } catch (e) {
      if (!_alive || state.currentId != id) return;
      _set(state.copyWith(loadingChat: false, chatError: e));
    }
  }

  void _schedule() {
    _poll?.cancel();
    final c = state.current;
    if (!_alive || c == null || !c.busy) return;
    // Quick while the model is writing, so words appear almost as they are written. Slow while it waits for a yes.
    _poll = Timer(Duration(milliseconds: c.running ? 500 : 4000), _tick);
  }

  Future<void> _tick() async {
    final id = state.currentId;
    if (!_alive || id == null || _polling) return;
    _polling = true;
    try {
      final page = await _repo.messages(id, since: _since);
      if (!_alive || state.currentId != id) return;
      _since = page.serverTime ?? _since;
      final byId = <String, AiMessage>{for (final m in state.messages) m.id: m};
      for (final m in page.messages) {
        byId[m.id] = m;
      }
      final merged = byId.values.toList()..sort((a, b) => a.seq.compareTo(b.seq));
      final wasBusy = state.current?.busy ?? false;
      _set(state.copyWith(current: page.conversation, messages: merged, clearChatError: true));
      if (wasBusy && !page.conversation.busy) {
        unawaited(loadList());
        _polling = false;
        await reload();
        return;
      }
    } catch (_) {
      // One failed poll is not worth a message. The next one tries again.
    } finally {
      _polling = false;
    }
    _schedule();
  }

  /// Sends a message. Starts a new chat when none is open. Throws when it could not be sent.
  Future<void> send(String text, {List<String> attachmentIds = const <String>[], List<AiMention> mentions = const <AiMention>[]}) async {
    _set(state.copyWith(sending: true));
    try {
      final sent = await _repo.send(conversationId: state.currentId, text: text, attachmentIds: attachmentIds, mentions: mentions);
      final fresh = state.currentId == null || state.currentId != sent.conversation.id;
      final list = <AiMessage>[...(fresh ? const <AiMessage>[] : state.messages)];
      if (!list.any((m) => m.id == sent.message.id)) list.add(sent.message);
      _set(state.copyWith(currentId: sent.conversation.id, current: sent.conversation, messages: list, sending: false, clearChatError: true));
      _since ??= DateTime.now().toUtc().subtract(const Duration(seconds: 3)).toIso8601String();
      unawaited(loadList());
      _schedule();
    } catch (e) {
      _set(state.copyWith(sending: false));
      rethrow;
    }
  }

  /// Answers the actions the agent asked about. [decisions] maps each tool call id to yes or no.
  Future<void> decide(AiMessage message, Map<String, bool> decisions) async {
    final id = state.currentId;
    if (id == null) return;
    _set(state.copyWith(deciding: <String>{...state.deciding, message.id}));
    try {
      await _repo.decide(id, message.id, decisions);
      await reload();
    } finally {
      _set(state.copyWith(deciding: <String>{...state.deciding}..remove(message.id)));
    }
  }

  Future<void> stop() async {
    final id = state.currentId;
    if (id == null) return;
    await _repo.stop(id);
    await reload();
  }

  Future<void> regenerate() async {
    final id = state.currentId;
    if (id == null) return;
    await _repo.regenerate(id);
    await reload();
  }

  Future<void> editMessage(AiMessage message, String text) async {
    final id = state.currentId;
    if (id == null) return;
    await _repo.editMessage(id, message.id, text);
    await reload();
  }

  Future<void> feedback(AiMessage message, String value) async {
    final id = state.currentId;
    if (id == null) return;
    await _repo.feedback(id, message.id, value);
    message.feedback = value.isEmpty ? null : value;
    _set(state.copyWith(messages: <AiMessage>[...state.messages]));
  }

  Future<void> rename(String id, String title) async {
    await _repo.editConversation(id, title: title);
    await _afterChange(id);
  }

  Future<void> pin(String id, bool pinned) async {
    await _repo.editConversation(id, pinned: pinned);
    await loadList();
  }

  Future<void> archive(String id, bool archived) async {
    await _repo.editConversation(id, archived: archived);
    if (state.currentId == id && archived != state.showArchived) newChat();
    await loadList();
  }

  Future<void> delete(String id) async {
    await _repo.deleteConversation(id);
    if (state.currentId == id) newChat();
    await loadList();
  }

  Future<void> _afterChange(String id) async {
    await loadList();
    if (state.currentId == id) {
      final c = state.conversations.where((x) => x.id == id).toList();
      if (c.isNotEmpty) _set(state.copyWith(current: c.first));
    }
  }
}

/// The chat of one person. The argument is true inside the developer portal and false for a Premisave account.
final aiChatProvider = NotifierProvider.autoDispose.family<AiChatController, AiChatState, bool>(AiChatController.new);

/// The reports the agent has written for this person.
final aiReportsProvider =
    FutureProvider.autoDispose.family<List<AiReport>, bool>((ref, developer) => ref.watch(aiRepositoryForProvider(developer)).reports());

/// The person's own AI settings. Reading never fails the screen: until they load, the defaults apply.
class AiPreferencesController extends AutoDisposeFamilyAsyncNotifier<AiPreferences, bool> {
  @override
  Future<AiPreferences> build(bool arg) async {
    try {
      return await ref.watch(aiRepositoryForProvider(arg)).preferences();
    } catch (_) {
      return const AiPreferences();
    }
  }

  AiRepository get _repo => ref.read(aiRepositoryForProvider(arg));

  /// Applies a change on screen at once, then saves it. When saving fails the old values come back and the error is thrown.
  Future<void> save({bool? enterToSend, bool? stepsOpen, String? defaultFile, String? emailReceipts, String? instructions}) async {
    final before = state.valueOrNull ?? const AiPreferences();
    state = AsyncData<AiPreferences>(before.copyWith(
      enterToSend: enterToSend,
      stepsOpen: stepsOpen,
      defaultFile: defaultFile,
      emailReceipts: emailReceipts,
      instructions: instructions,
    ));
    try {
      final saved = await _repo.savePreferences(
        enterToSend: enterToSend,
        stepsOpen: stepsOpen,
        defaultFile: defaultFile,
        emailReceipts: emailReceipts,
        instructions: instructions,
      );
      state = AsyncData<AiPreferences>(saved);
    } catch (e) {
      state = AsyncData<AiPreferences>(before);
      rethrow;
    }
  }

  Future<void> reset() async {
    state = AsyncData<AiPreferences>(await _repo.resetPreferences());
  }
}

final aiPreferencesProvider = AsyncNotifierProvider.autoDispose.family<AiPreferencesController, AiPreferences, bool>(AiPreferencesController.new);

/// The settings of the AI service, for administrators.
final aiSettingsProvider = FutureProvider.autoDispose<List<AiSetting>>((ref) => ref.watch(aiRepositoryProvider).settings());

/// The readable sentence for an error.
String aiErrorText(Object e) => ApiException.from(e).message;
