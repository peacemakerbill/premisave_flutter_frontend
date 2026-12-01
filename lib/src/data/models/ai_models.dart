import 'json_utils.dart';

/// One provider the AI service can talk to: Claude, DeepSeek or OpenAI.
class AiProviderInfo {
  AiProviderInfo(Map<String, dynamic> j)
      : id = strOr(j['id']),
        label = strOr(j['label'], strOr(j['id'])),
        configured = boolOr(j['configured']),
        model = str(j['model']),
        active = boolOr(j['active']);

  final String id;
  final String label;
  final bool configured;
  final String? model;
  final bool active;
}

/// What the AI service says about itself and about the person asking.
class AiStatus {
  AiStatus(Map<String, dynamic> j)
      : enabled = boolOr(j['enabled'], true),
        provider = strOr(j['provider']),
        providerLabel = strOr(j['providerLabel']),
        model = str(j['model']),
        ready = boolOr(j['ready']),
        providers = mapList(j['providers']).map(AiProviderInfo.new).toList(),
        confirmMode = strOr(j['confirmMode']),
        allowMoney = boolOr(j['allowMoney']),
        toolCount = mapList(j['tools']).length,
        catalogEndpoints = intOr(j['catalogEndpoints']),
        admin = boolOr(asMap(j['me'])['admin']),
        developerConnected = boolOr(asMap(j['me'])['developerConnected']),
        email = str(asMap(j['me'])['email']);

  final bool enabled;
  final String provider;
  final String providerLabel;
  final String? model;

  /// At least one provider has a key.
  final bool ready;
  final List<AiProviderInfo> providers;
  final String confirmMode;
  final bool allowMoney;
  final int toolCount;
  final int catalogEndpoints;
  final bool admin;
  final bool developerConnected;
  final String? email;
}

class AiConversation {
  AiConversation(Map<String, dynamic> j)
      : id = strOr(j['id']),
        title = strOr(j['title'], 'New chat'),
        pinned = boolOr(j['pinned']),
        archived = boolOr(j['archived']),
        preview = strOr(j['preview']),
        runState = strOr(j['runState'], 'IDLE'),
        runError = str(j['runError']),
        createdAt = dateOrNull(j['createdAt']),
        updatedAt = dateOrNull(j['updatedAt']);

  final String id;
  final String title;
  final bool pinned;
  final bool archived;
  final String preview;

  /// IDLE, RUNNING, WAITING_APPROVAL or ERROR.
  final String runState;
  final String? runError;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get running => runState == 'RUNNING';
  bool get waitingApproval => runState == 'WAITING_APPROVAL';

  /// The agent is still working on the last message, or waiting for an answer.
  bool get busy => running || waitingApproval;
}

/// A file attached to a message.
class AiAttachment {
  AiAttachment(Map<String, dynamic> j)
      : id = strOr(j['id']),
        name = strOr(j['name'], 'file'),
        contentType = strOr(j['contentType']),
        size = intOr(j['size']),
        image = boolOr(j['image']) || strOr(j['contentType']).startsWith('image/');

  final String id;
  final String name;
  final String contentType;
  final int size;
  final bool image;
}

/// A service, report or person tagged with @ in a message.
class AiMention {
  AiMention({required this.kind, required this.id, required this.label, this.email, this.sub, this.picture});

  AiMention.fromJson(Map<String, dynamic> j)
      : kind = strOr(j['kind']).toUpperCase(),
        id = strOr(j['id']),
        label = strOr(j['label']),
        email = str(j['email']),
        sub = str(j['sub']),
        picture = str(j['picture']);

  /// SERVICE, REPORT or PERSON.
  final String kind;
  final String id;
  final String label;
  final String? email;
  final String? sub;
  final String? picture;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'kind': kind,
        'id': id,
        'label': label,
        if (email != null) 'email': email,
        if (picture != null) 'picture': picture,
      };

  bool same(AiMention o) => kind == o.kind && id == o.id;
}

/// One line of what a change will do, such as Amount and 500.
class AiDetail {
  AiDetail(Map<String, dynamic> j)
      : label = strOr(j['label']),
        value = strOr(j['value']);

  final String label;
  final String value;
}

/// A report a call wrote, to open.
class AiReportRef {
  AiReportRef(Map<String, dynamic> j)
      : id = strOr(j['id']),
        title = strOr(j['title']),
        format = strOr(j['format']),
        filename = strOr(j['filename']),
        size = intOr(j['size']);

  final String id;
  final String title;
  final String format;
  final String filename;

  /// Bytes of the file, 0 when the server did not say.
  final int size;
}

/// One thing the agent did, or asks to do, while answering. The server sends a plain title and the facts of a change, never the
/// endpoint, the request or the answer of a service.
class AiToolCall {
  AiToolCall(Map<String, dynamic> j)
      : id = strOr(j['id']),
        kind = strOr(j['kind'], 'info'),
        title = strOr(j['title'], 'Working on it'),
        status = strOr(j['status']),
        risk = strOr(j['risk'], 'READ'),
        details = mapList(j['details']).map(AiDetail.new).toList(),
        result = strOr(j['result']),
        auto = boolOr(j['auto']),
        report = j['report'] is Map ? AiReportRef(asMap(j['report'])) : null;

  final String id;

  /// lookup, change, delete, money, email, report or info.
  final String kind;
  final String title;

  /// PENDING_APPROVAL, APPROVED, RUNNING, DONE, ERROR or DENIED.
  final String status;

  /// READ, SAFE, WRITE, DELETE, MONEY or EMAIL.
  final String risk;

  /// The plain facts of a change that waits for a yes. Empty once it has run.
  final List<AiDetail> details;

  /// One plain sentence on how it went.
  final String result;
  final bool auto;
  final AiReportRef? report;

  bool get pending => status == 'PENDING_APPROVAL';
  bool get running => status == 'RUNNING' || status == 'APPROVED';
  bool get failed => status == 'ERROR';
  bool get denied => status == 'DENIED';
  bool get done => status == 'DONE';
  bool get sensitive => risk == 'MONEY' || risk == 'EMAIL' || risk == 'DELETE';
}

class AiMessage {
  AiMessage(Map<String, dynamic> j)
      : id = strOr(j['id']),
        conversationId = strOr(j['conversationId']),
        seq = intOr(j['seq']),
        role = strOr(j['role']),
        content = strOr(j['content']),
        toolCalls = mapList(j['toolCalls']).map(AiToolCall.new).toList(),
        attachments = mapList(j['attachments']).map(AiAttachment.new).toList(),
        mentions = mapList(j['mentions']).map(AiMention.fromJson).toList(),
        feedback = str(j['feedback']),
        status = strOr(j['status'], 'done'),
        error = str(j['error']),
        createdAt = dateOrNull(j['createdAt']),
        updatedAt = dateOrNull(j['updatedAt']),
        editedAt = dateOrNull(j['editedAt']);

  final String id;
  final String conversationId;
  final int seq;

  /// user or assistant. Other roles carry tool results and are not shown.
  final String role;
  final String content;
  final List<AiToolCall> toolCalls;
  final List<AiAttachment> attachments;
  final List<AiMention> mentions;

  /// UP, DOWN or null.
  String? feedback;
  final String status;
  final String? error;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? editedAt;

  bool get isUser => role == 'user';
  bool get isAssistant => role == 'assistant';
  bool get shown => isUser || isAssistant;
  bool get hasPending => toolCalls.any((c) => c.pending);

  /// An answer in words that the model is still writing. It is not copied or rated yet.
  bool get streaming => isAssistant && status == 'running' && toolCalls.isEmpty;
}

/// What one poll of a chat brings back.
class AiMessagePage {
  AiMessagePage(Map<String, dynamic> j)
      : conversation = AiConversation(asMap(j['conversation'])),
        messages = mapList(j['messages']).map(AiMessage.new).toList(),
        serverTime = str(j['serverTime']);

  final AiConversation conversation;
  final List<AiMessage> messages;
  final String? serverTime;
}

class AiReport {
  AiReport(Map<String, dynamic> j)
      : id = strOr(j['id']),
        title = strOr(j['title'], 'Report'),
        format = strOr(j['format'], 'markdown'),
        filename = strOr(j['filename']),
        content = str(j['content']),
        size = intOr(j['size']),
        imageBase64 = str(j['imageBase64']),
        createdAt = dateOrNull(j['createdAt']);

  final String id;
  final String title;
  final String format;
  final String filename;
  final String? content;
  final int size;

  /// The picture itself for a png chart, so it can be shown without a second request.
  final String? imageBase64;
  final DateTime? createdAt;

  String get ext => switch (format.toLowerCase()) {
        'markdown' => 'md',
        'text' => 'txt',
        final f => f,
      };

  bool get isImage => format.toLowerCase() == 'png' || format.toLowerCase() == 'svg';

  /// pdf, docx and xlsx are real files the app cannot draw, so they are downloaded and opened elsewhere.
  bool get isBinaryDocument => const <String>{'pdf', 'docx', 'xlsx'}.contains(format.toLowerCase());

  /// A word for the kind of file, for the label next to the size.
  String get kindLabel => switch (format.toLowerCase()) {
        'pdf' => 'PDF document',
        'docx' => 'Word document',
        'xlsx' => 'Excel workbook',
        'csv' => 'CSV file',
        'png' => 'PNG image',
        'svg' => 'SVG image',
        'markdown' => 'Markdown file',
        'json' => 'JSON file',
        'html' => 'HTML file',
        _ => 'Text file',
      };

  String get mime => switch (format.toLowerCase()) {
        'pdf' => 'application/pdf',
        'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'png' => 'image/png',
        'svg' => 'image/svg+xml',
        'csv' => 'text/csv',
        'markdown' => 'text/markdown',
        'html' => 'text/html',
        'json' => 'application/json',
        _ => 'text/plain',
      };

  /// The name to save under: the one the server chose, or one made from the title.
  String get saveName {
    if (filename.isNotEmpty) return filename;
    final base = title.replaceAll(RegExp(r'[^A-Za-z0-9._ -]'), '').trim();
    return '${base.isEmpty ? 'report' : base}.$ext';
  }
}

/// A person's own settings for Premisave AI. They live on the server so they follow the person to every device.
class AiPreferences {
  const AiPreferences({
    this.enterToSend = true,
    this.stepsOpen = false,
    this.defaultFile = 'auto',
    this.emailReceipts = 'follow',
    this.instructions = '',
    this.instructionsMax = 1000,
    this.workspaceReceipts = true,
    this.fileChoices = const <String>['auto', 'pdf', 'docx', 'xlsx', 'csv', 'markdown', 'text'],
    this.receiptChoices = const <String>['follow', 'on', 'off'],
  });

  factory AiPreferences.fromJson(Map<String, dynamic> j) {
    final options = asMap(j['options']);
    final files = stringList(options['defaultFile']);
    final receipts = stringList(options['emailReceipts']);
    const d = AiPreferences();
    return AiPreferences(
      enterToSend: boolOr(j['enterToSend'], true),
      stepsOpen: boolOr(j['stepsOpen']),
      defaultFile: strOr(j['defaultFile'], 'auto'),
      emailReceipts: strOr(j['emailReceipts'], 'follow'),
      instructions: strOr(j['instructions']),
      instructionsMax: intOr(j['instructionsMax'], 1000),
      workspaceReceipts: boolOr(j['workspaceReceipts'], true),
      fileChoices: files.isEmpty ? d.fileChoices : files,
      receiptChoices: receipts.isEmpty ? d.receiptChoices : receipts,
    );
  }

  /// Enter sends and Shift+Enter starts a new line. Off, Enter starts a new line and Ctrl+Enter sends.
  final bool enterToSend;

  /// Show the steps of an answer open instead of folded.
  final bool stepsOpen;

  /// The file type to make when a person asks for a document without naming one. auto lets the agent choose.
  final String defaultFile;

  /// follow (what the workspace decides), on or off.
  final String emailReceipts;
  final String instructions;
  final int instructionsMax;

  /// What the workspace does about receipts, shown next to the choice.
  final bool workspaceReceipts;
  final List<String> fileChoices;
  final List<String> receiptChoices;

  AiPreferences copyWith({bool? enterToSend, bool? stepsOpen, String? defaultFile, String? emailReceipts, String? instructions}) {
    return AiPreferences(
      enterToSend: enterToSend ?? this.enterToSend,
      stepsOpen: stepsOpen ?? this.stepsOpen,
      defaultFile: defaultFile ?? this.defaultFile,
      emailReceipts: emailReceipts ?? this.emailReceipts,
      instructions: instructions ?? this.instructions,
      instructionsMax: instructionsMax,
      workspaceReceipts: workspaceReceipts,
      fileChoices: fileChoices,
      receiptChoices: receiptChoices,
    );
  }
}

/// One setting of the AI service on the admin dashboard. A secret (an API key) never comes back whole: [value] is masked.
class AiSetting {
  AiSetting(Map<String, dynamic> j)
      : key = strOr(j['key']),
        label = strOr(j['label'], strOr(j['key'])),
        group = strOr(j['group'], 'General'),
        kind = strOr(j['kind'], 'text'),
        description = strOr(j['description']),
        envName = str(j['envName']),
        choices = stringList(j['choices']),
        secret = boolOr(j['secret']),
        source = strOr(j['source'], 'DEFAULT'),
        overridden = boolOr(j['overridden']),
        hasValue = boolOr(j['hasValue']),
        value = str(j['value']),
        envValue = str(j['envValue']),
        warning = str(j['warning']),
        updatedBy = str(j['updatedBy']),
        updatedAt = dateOrNull(j['updatedAt']);

  final String key;
  final String label;
  final String group;

  /// text, long_text, url, number, switch, choice or secret.
  final String kind;
  final String description;
  final String? envName;
  final List<String> choices;
  final bool secret;

  /// DATABASE when saved on the dashboard, ENV when .env gives it, DEFAULT otherwise.
  final String source;
  final bool overridden;
  final bool hasValue;
  final String? value;
  final String? envValue;
  final String? warning;
  final String? updatedBy;
  final DateTime? updatedAt;

  bool get isSwitch => kind == 'switch';
  bool get isOn => (value ?? '').toLowerCase() == 'true';
  bool get isChoice => kind == 'choice';
}

/// The answer to "does this key work".
class AiProbe {
  AiProbe(Map<String, dynamic> j)
      : ok = boolOr(j['ok']),
        model = str(j['model']),
        reply = str(j['reply']),
        error = str(j['error']),
        millis = intOr(j['millis']);

  final bool ok;
  final String? model;
  final String? reply;
  final String? error;
  final int millis;
}
