import 'json_utils.dart';

// ---------------------------------------------------------------------------------------------------------------
// Options and limits for the application form
// ---------------------------------------------------------------------------------------------------------------

class TechOption {
  TechOption(Map<String, dynamic> j)
      : value = strOr(j['value']),
        label = strOr(j['label'] ?? j['value']),
        description = str(j['description']);

  final String value;
  final String label;
  final String? description;
}

class TechDocType {
  TechDocType(Map<String, dynamic> j)
      : value = strOr(j['value']),
        label = strOr(j['label']),
        description = strOr(j['description']),
        allowsMultiple = boolOr(j['allowsMultiple']),
        maxFiles = intOr(j['maxFiles'], 1),
        proof = boolOr(j['proof']);

  final String value;
  final String label;
  final String description;
  final bool allowsMultiple;
  final int maxFiles;

  /// Counts as proof of work for the "at least one" rule.
  final bool proof;
}

class TechLimits {
  TechLimits(Map<String, dynamic> j)
      : maxFileBytes = intOr(j['maxFileBytes'], 8 * 1024 * 1024),
        maxFileLabel = strOr(j['maxFileLabel'], '8MB'),
        maxDocuments = intOr(j['maxDocuments'], 20);

  final int maxFileBytes;
  final String maxFileLabel;
  final int maxDocuments;
}

class TechMeta {
  TechMeta(Map<String, dynamic> j)
      : categories = mapList(j['categories']).map(TechOption.new).toList(),
        skillLevels = mapList(j['skillLevels']).map(TechOption.new).toList(),
        documentTypes = mapList(j['documentTypes']).map(TechDocType.new).toList(),
        limits = TechLimits(asMap(j['limits'])),
        skillSuggestions = stringList(j['skillSuggestions']);

  final List<TechOption> categories;
  final List<TechOption> skillLevels;
  final List<TechDocType> documentTypes;
  final TechLimits limits;
  final List<String> skillSuggestions;

  String categoryLabel(String value) {
    for (final c in categories) {
      if (c.value == value) return c.label;
    }
    return _titleCase(value);
  }

  String levelLabel(String value) {
    for (final l in skillLevels) {
      if (l.value == value) return l.label;
    }
    return _titleCase(value);
  }
}

String _titleCase(String v) {
  final words = v.toLowerCase().split('_').where((w) => w.isNotEmpty);
  return words.map((w) => '${w[0].toUpperCase()}${w.substring(1)}').join(' ');
}

/// The label for a work type when the full options list is not at hand.
String techCategoryName(String value) => _titleCase(value);

// ---------------------------------------------------------------------------------------------------------------
// Skills
// ---------------------------------------------------------------------------------------------------------------

/// How good a technician says they are at one thing, for example "Pipe fitting, Expert".
class TechSkill {
  TechSkill({required this.name, this.level = 'INTERMEDIATE', this.levelLabel = 'Intermediate', this.years});

  TechSkill.fromJson(Map<String, dynamic> j)
      : name = strOr(j['name']),
        level = strOr(j['level'], 'INTERMEDIATE'),
        levelLabel = strOr(j['levelLabel'], _titleCase(strOr(j['level'], 'INTERMEDIATE'))),
        years = intOrNull(j['years']);

  final String name;
  final String level;
  final String levelLabel;
  final int? years;

  Map<String, dynamic> toJson() => <String, dynamic>{'name': name, 'level': level, if (years != null) 'years': years};
}

// ---------------------------------------------------------------------------------------------------------------
// The application
// ---------------------------------------------------------------------------------------------------------------

class TechDocument {
  TechDocument(Map<String, dynamic> j)
      : id = strOr(j['id']),
        type = strOr(j['type']),
        typeLabel = strOr(j['typeLabel']),
        fileName = strOr(j['fileName'], 'document'),
        mimeType = strOr(j['mimeType']),
        sizeBytes = intOr(j['sizeBytes']),
        description = str(j['description']),
        uploadedAt = dateOrNull(j['uploadedAt']);

  final String id;
  final String type;
  final String typeLabel;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final String? description;
  final DateTime? uploadedAt;

  bool get isImage => mimeType.startsWith('image/');
}

class TechEvent {
  TechEvent(Map<String, dynamic> j)
      : status = strOr(j['status']),
        statusLabel = strOr(j['statusLabel']),
        message = strOr(j['message']),
        actorName = str(j['actorName']),
        byApplicant = boolOr(j['byApplicant']),
        at = dateOrNull(j['at']);

  final String status;
  final String statusLabel;
  final String message;
  final String? actorName;
  final bool byApplicant;
  final DateTime? at;
}

class TechNote {
  TechNote(Map<String, dynamic> j)
      : id = strOr(j['id']),
        authorName = strOr(j['authorName']),
        authorRole = strOr(j['authorRole']),
        text = strOr(j['text']),
        at = dateOrNull(j['at']);

  final String id;
  final String authorName;
  final String authorRole;
  final String text;
  final DateTime? at;
}

class TechApplication {
  TechApplication(Map<String, dynamic> j)
      : id = strOr(j['id']),
        applicationNumber = strOr(j['applicationNumber']),
        status = strOr(j['status']),
        statusLabel = strOr(j['statusLabel']),
        statusDescription = strOr(j['statusDescription']),
        statusColor = str(j['statusColor']),
        editable = boolOr(j['editable']),
        finalState = boolOr(j['finalState']),
        categories = stringList(j['categories']),
        skills = mapList(j['skills']).map(TechSkill.fromJson).toList(),
        headline = str(j['headline']),
        bio = str(j['bio']),
        yearsExperience = intOrNull(j['yearsExperience']),
        businessName = str(j['businessName']),
        baseLatitude = doubleOrNull(j['baseLatitude']),
        baseLongitude = doubleOrNull(j['baseLongitude']),
        baseAddress = str(j['baseAddress']),
        city = str(j['city']),
        country = str(j['country']),
        serviceRadiusKm = intOrNull(j['serviceRadiusKm']),
        callOutFee = doubleOrNull(j['callOutFee']),
        hourlyRate = doubleOrNull(j['hourlyRate']),
        currency = str(j['currency']),
        termsAccepted = boolOr(j['termsAccepted']),
        documents = mapList(j['documents']).map(TechDocument.new).toList(),
        events = mapList(j['events']).map(TechEvent.new).toList(),
        latestReviewerMessage = str(j['latestReviewerMessage']),
        issues = stringList(j['issues']),
        submittedAt = dateOrNull(j['submittedAt']),
        decidedAt = dateOrNull(j['decidedAt']),
        createdAt = dateOrNull(j['createdAt']);

  final String id;
  final String applicationNumber;
  final String status;
  final String statusLabel;
  final String statusDescription;
  final String? statusColor;
  final bool editable;
  final bool finalState;
  final List<String> categories;
  final List<TechSkill> skills;
  final String? headline;
  final String? bio;
  final int? yearsExperience;
  final String? businessName;
  final double? baseLatitude;
  final double? baseLongitude;
  final String? baseAddress;
  final String? city;
  final String? country;
  final int? serviceRadiusKm;
  final double? callOutFee;
  final double? hourlyRate;
  final String? currency;
  final bool termsAccepted;
  final List<TechDocument> documents;
  final List<TechEvent> events;
  final String? latestReviewerMessage;

  /// What is still missing before the application can be sent. Empty means ready.
  final List<String> issues;
  final DateTime? submittedAt;
  final DateTime? decidedAt;
  final DateTime? createdAt;

  bool get isDraft => status == 'DRAFT';
  bool get needsChanges => status == 'INFO_REQUESTED';
  bool get approved => status == 'APPROVED';
  bool get rejected => status == 'REJECTED';
  bool get waiting => status == 'SUBMITTED' || status == 'IN_REVIEW';
  bool get hasPoint => baseLatitude != null && baseLongitude != null;
}

class TechMine {
  TechMine(Map<String, dynamic> j)
      : canApply = boolOr(j['canApply']),
        reason = str(j['reason']),
        application = j['application'] == null ? null : TechApplication(asMap(j['application']));

  final bool canApply;
  final String? reason;
  final TechApplication? application;
}

class TechStaffApplication {
  TechStaffApplication(Map<String, dynamic> j)
      : application = TechApplication(asMap(j['application'])),
        applicantId = strOr(j['applicantId']),
        applicantName = strOr(j['applicantName']),
        applicantEmail = strOr(j['applicantEmail']),
        applicantPhone = str(j['applicantPhone']),
        reviewerName = str(j['reviewerName']),
        notes = mapList(j['notes']).map(TechNote.new).toList();

  final TechApplication application;
  final String applicantId;
  final String applicantName;
  final String applicantEmail;
  final String? applicantPhone;
  final String? reviewerName;
  final List<TechNote> notes;
}

class TechApplicationSummary {
  TechApplicationSummary(Map<String, dynamic> j)
      : id = strOr(j['id']),
        applicationNumber = strOr(j['applicationNumber']),
        status = strOr(j['status']),
        statusLabel = strOr(j['statusLabel']),
        statusColor = str(j['statusColor']),
        applicantName = strOr(j['applicantName']),
        applicantEmail = strOr(j['applicantEmail']),
        city = str(j['city']),
        country = str(j['country']),
        categories = stringList(j['categories']),
        documentCount = intOr(j['documentCount']),
        reviewerName = str(j['reviewerName']),
        submittedAt = dateOrNull(j['submittedAt']);

  final String id;
  final String applicationNumber;
  final String status;
  final String statusLabel;
  final String? statusColor;
  final String applicantName;
  final String applicantEmail;
  final String? city;
  final String? country;
  final List<String> categories;
  final int documentCount;
  final String? reviewerName;
  final DateTime? submittedAt;
}

class TechStats {
  TechStats(Map<String, dynamic> j)
      : total = intOr(j['total']),
        awaitingReview = intOr(j['awaitingReview']),
        inReview = intOr(j['inReview']),
        infoRequested = intOr(j['infoRequested']),
        approved = intOr(j['approved']),
        rejected = intOr(j['rejected']);

  final int total;
  final int awaitingReview;
  final int inReview;
  final int infoRequested;
  final int approved;
  final int rejected;
}

class PageResult<T> {
  const PageResult({required this.content, required this.page, required this.totalPages, required this.totalElements});

  final List<T> content;
  final int page;
  final int totalPages;
  final int totalElements;

  bool get hasMore => page + 1 < totalPages;
}

// ---------------------------------------------------------------------------------------------------------------
// Technicians as customers see them
// ---------------------------------------------------------------------------------------------------------------

class TechnicianProfile {
  TechnicianProfile(Map<String, dynamic> j)
      : userId = strOr(j['userId']),
        fullName = strOr(j['fullName'], 'Technician'),
        profilePictureUrl = str(j['profilePictureUrl']),
        identityVerified = boolOr(j['identityVerified']),
        headline = str(j['headline']),
        bio = str(j['bio']),
        businessName = str(j['businessName']),
        yearsExperience = intOrNull(j['yearsExperience']),
        categories = stringList(j['categories']),
        skills = mapList(j['skills']).map(TechSkill.fromJson).toList(),
        city = str(j['city']),
        country = str(j['country']),
        serviceRadiusKm = intOrNull(j['serviceRadiusKm']),
        availability = strOr(j['availability'], 'OFFLINE'),
        availabilityLabel = strOr(j['availabilityLabel']),
        availabilityNote = str(j['availabilityNote']),
        callOutFee = doubleOrNull(j['callOutFee']),
        hourlyRate = doubleOrNull(j['hourlyRate']),
        currency = str(j['currency']),
        ratingAverage = doubleOrNull(j['ratingAverage']) ?? 0,
        ratingCount = intOr(j['ratingCount']),
        jobsCompleted = intOr(j['jobsCompleted']),
        distanceKm = doubleOrNull(j['distanceKm']),
        withinServiceArea = boolOr(j['withinServiceArea']),
        memberSince = dateOrNull(j['memberSince']);

  final String userId;
  final String fullName;
  final String? profilePictureUrl;
  final bool identityVerified;
  final String? headline;
  final String? bio;
  final String? businessName;
  final int? yearsExperience;
  final List<String> categories;
  final List<TechSkill> skills;
  final String? city;
  final String? country;
  final int? serviceRadiusKm;
  final String availability;
  final String availabilityLabel;
  final String? availabilityNote;
  final double? callOutFee;
  final double? hourlyRate;
  final String? currency;
  final double ratingAverage;
  final int ratingCount;
  final int jobsCompleted;
  final double? distanceKm;
  final bool withinServiceArea;
  final DateTime? memberSince;

  bool get isAvailable => availability == 'AVAILABLE';

  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'T';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  String get place => <String?>[city, country].where((e) => e != null && e.isNotEmpty).join(', ');
}

class MyTechnician {
  MyTechnician(Map<String, dynamic> j)
      : profile = TechnicianProfile(asMap(j['profile'])),
        baseLatitude = doubleOrNull(j['baseLatitude']),
        baseLongitude = doubleOrNull(j['baseLongitude']),
        baseAddress = str(j['baseAddress']),
        lastLocationAt = dateOrNull(j['lastLocationAt']);

  final TechnicianProfile profile;
  final double? baseLatitude;
  final double? baseLongitude;
  final String? baseAddress;
  final DateTime? lastLocationAt;

  /// The technician is sharing where they are right now, and the share is recent enough to count.
  bool get sharingLocation => lastLocationAt != null && DateTime.now().difference(lastLocationAt!.toLocal()).inHours < 3;
}

class TechReview {
  TechReview(Map<String, dynamic> j)
      : id = strOr(j['id']),
        raterName = strOr(j['raterName'], 'A customer'),
        stars = intOr(j['stars']),
        comment = str(j['comment']),
        createdAt = dateOrNull(j['createdAt']);

  final String id;
  final String raterName;
  final int stars;
  final String? comment;
  final DateTime? createdAt;
}

class TechnicianCard {
  TechnicianCard(Map<String, dynamic> j)
      : technician = TechnicianProfile(asMap(j['technician'])),
        activeJobs = intOr(j['activeJobs']),
        readyNow = boolOr(j['readyNow']),
        readyLabel = strOr(j['readyLabel']);

  final TechnicianProfile technician;
  final int activeJobs;
  final bool readyNow;
  final String readyLabel;
}

class TechnicianDetail {
  TechnicianDetail(Map<String, dynamic> j)
      : card = TechnicianCard(asMap(j['card'])),
        reviews = mapList(j['reviews']).map(TechReview.new).toList();

  final TechnicianCard card;
  final List<TechReview> reviews;
}

// ---------------------------------------------------------------------------------------------------------------
// Jobs
// ---------------------------------------------------------------------------------------------------------------

class JobOfferModel {
  JobOfferModel(Map<String, dynamic> j)
      : id = strOr(j['id']),
        by = strOr(j['by']),
        byName = strOr(j['byName']),
        amount = doubleOrNull(j['amount']) ?? 0,
        message = str(j['message']),
        state = strOr(j['state']),
        at = dateOrNull(j['at']);

  final String id;

  /// CUSTOMER or TECHNICIAN.
  final String by;
  final String byName;
  final double amount;
  final String? message;

  /// PENDING, ACCEPTED or SUPERSEDED.
  final String state;
  final DateTime? at;

  bool get byCustomer => by == 'CUSTOMER';
  bool get pending => state == 'PENDING';
}

class JobEventModel {
  JobEventModel(Map<String, dynamic> j)
      : status = strOr(j['status']),
        text = strOr(j['text']),
        actorName = str(j['actorName']),
        at = dateOrNull(j['at']);

  final String status;
  final String text;
  final String? actorName;
  final DateTime? at;
}

class JobModel {
  JobModel(Map<String, dynamic> j)
      : id = strOr(j['id']),
        reference = strOr(j['reference']),
        status = strOr(j['status']),
        statusLabel = strOr(j['statusLabel']),
        statusDescription = strOr(j['statusDescription']),
        yourParty = str(j['yourParty']),
        otherPartyId = str(j['otherPartyId']),
        otherPartyName = str(j['otherPartyName']),
        customerUserId = strOr(j['customerUserId']),
        customerName = strOr(j['customerName']),
        customerType = strOr(j['customerType']),
        technicianUserId = strOr(j['technicianUserId']),
        technicianName = strOr(j['technicianName']),
        category = strOr(j['category']),
        title = strOr(j['title']),
        description = str(j['description']),
        urgency = strOr(j['urgency'], 'NORMAL'),
        urgencyLabel = strOr(j['urgencyLabel']),
        preferredAt = dateOrNull(j['preferredAt']),
        budget = doubleOrNull(j['budget']),
        propertyId = str(j['propertyId']),
        propertyTitle = str(j['propertyTitle']),
        rentalUnitId = str(j['rentalUnitId']),
        unitNumber = str(j['unitNumber']),
        maintenanceId = str(j['maintenanceId']),
        address = str(j['address']),
        latitude = doubleOrNull(j['latitude']),
        longitude = doubleOrNull(j['longitude']),
        offers = mapList(j['offers']).map(JobOfferModel.new).toList(),
        latestOffer = j['latestOffer'] == null ? null : JobOfferModel(asMap(j['latestOffer'])),
        events = mapList(j['events']).map(JobEventModel.new).toList(),
        agreedAmount = doubleOrNull(j['agreedAmount']),
        currency = strOr(j['currency'], 'USD'),
        paymentStatus = strOr(j['paymentStatus'], 'NONE'),
        paymentFailureReason = str(j['paymentFailureReason']),
        paidAt = dateOrNull(j['paidAt']),
        completionNote = str(j['completionNote']),
        declineReason = str(j['declineReason']),
        cancelReason = str(j['cancelReason']),
        ratingStars = intOrNull(j['ratingStars']),
        ratingComment = str(j['ratingComment']),
        actions = stringList(j['actions']),
        createdAt = dateOrNull(j['createdAt']),
        agreedAt = dateOrNull(j['agreedAt']),
        startedAt = dateOrNull(j['startedAt']),
        doneAt = dateOrNull(j['doneAt']),
        updatedAt = dateOrNull(j['updatedAt']);

  final String id;
  final String reference;
  final String status;
  final String statusLabel;
  final String statusDescription;

  /// CUSTOMER, TECHNICIAN, or null for an administrator reading the job.
  final String? yourParty;
  final String? otherPartyId;
  final String? otherPartyName;
  final String customerUserId;
  final String customerName;
  final String customerType;
  final String technicianUserId;
  final String technicianName;
  final String category;
  final String title;
  final String? description;
  final String urgency;
  final String urgencyLabel;
  final DateTime? preferredAt;
  final double? budget;
  final String? propertyId;
  final String? propertyTitle;
  final String? rentalUnitId;
  final String? unitNumber;
  final String? maintenanceId;
  final String? address;
  final double? latitude;
  final double? longitude;
  final List<JobOfferModel> offers;
  final JobOfferModel? latestOffer;
  final List<JobEventModel> events;
  final double? agreedAmount;
  final String currency;
  final String paymentStatus;
  final String? paymentFailureReason;
  final DateTime? paidAt;
  final String? completionNote;
  final String? declineReason;
  final String? cancelReason;
  final int? ratingStars;
  final String? ratingComment;

  /// What the signed in person can do right now: QUOTE, COUNTER, ACCEPT_OFFER, DECLINE, CANCEL, START, DONE, PAY, RATE.
  final List<String> actions;
  final DateTime? createdAt;
  final DateTime? agreedAt;
  final DateTime? startedAt;
  final DateTime? doneAt;
  final DateTime? updatedAt;

  bool can(String action) => actions.contains(action);
  bool get asCustomer => yourParty == 'CUSTOMER';
  bool get asTechnician => yourParty == 'TECHNICIAN';
  bool get isOpen => const <String>{'REQUESTED', 'NEGOTIATING', 'AGREED', 'IN_PROGRESS', 'WORK_DONE'}.contains(status);
  bool get isUrgent => urgency == 'URGENT';

  /// The place in words: the unit and property when there is one, otherwise the address.
  String get where {
    final parts = <String>[
      if (unitNumber != null) 'Unit $unitNumber',
      if (propertyTitle != null) propertyTitle!,
    ];
    if (parts.isNotEmpty) return parts.join(', ');
    return address ?? '';
  }
}

class MonthEarning {
  MonthEarning(Map<String, dynamic> j)
      : month = strOr(j['month']),
        label = strOr(j['label']),
        amount = doubleOrNull(j['amount']) ?? 0,
        jobs = intOr(j['jobs']);

  final String month;
  final String label;
  final double amount;
  final int jobs;
}

class TechDashboard {
  TechDashboard(Map<String, dynamic> j)
      : availability = strOr(j['availability'], 'OFFLINE'),
        availabilityLabel = strOr(j['availabilityLabel']),
        ratingAverage = doubleOrNull(j['ratingAverage']) ?? 0,
        ratingCount = intOr(j['ratingCount']),
        jobsCompleted = intOr(j['jobsCompleted']),
        newRequests = intOr(j['newRequests']),
        negotiating = intOr(j['negotiating']),
        toStart = intOr(j['toStart']),
        inProgress = intOr(j['inProgress']),
        awaitingPayment = intOr(j['awaitingPayment']),
        completed = intOr(j['completed']),
        earningsTotal = doubleOrNull(j['earningsTotal']) ?? 0,
        earningsThisMonth = doubleOrNull(j['earningsThisMonth']) ?? 0,
        awaitingAmount = doubleOrNull(j['awaitingAmount']) ?? 0,
        currency = strOr(j['currency'], 'USD'),
        months = mapList(j['months']).map(MonthEarning.new).toList(),
        upNext = mapList(j['upNext']).map(JobModel.new).toList(),
        recentReviews = mapList(j['recentReviews']).map(TechReview.new).toList();

  final String availability;
  final String availabilityLabel;
  final double ratingAverage;
  final int ratingCount;
  final int jobsCompleted;
  final int newRequests;
  final int negotiating;
  final int toStart;
  final int inProgress;
  final int awaitingPayment;
  final int completed;
  final double earningsTotal;
  final double earningsThisMonth;
  final double awaitingAmount;
  final String currency;
  final List<MonthEarning> months;
  final List<JobModel> upNext;
  final List<TechReview> recentReviews;

  int get open => newRequests + negotiating + toStart + inProgress + awaitingPayment;
}

class CustomerSummary {
  CustomerSummary(Map<String, dynamic> j)
      : open = intOr(j['open']),
        needsYourReply = intOr(j['needsYourReply']),
        waitingToBePaid = intOr(j['waitingToBePaid']),
        toRate = intOr(j['toRate']),
        completed = intOr(j['completed']),
        totalPaid = doubleOrNull(j['totalPaid']) ?? 0,
        currency = strOr(j['currency'], 'USD');

  final int open;
  final int needsYourReply;
  final int waitingToBePaid;
  final int toRate;
  final int completed;
  final double totalPaid;
  final String currency;

  /// Jobs that need the customer to do something.
  int get needsAction => needsYourReply + waitingToBePaid + toRate;
}
