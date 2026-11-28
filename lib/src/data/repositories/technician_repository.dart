import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../models/json_utils.dart';
import '../models/technician_models.dart';
import 'messenger_repository.dart' show LocalFile;

/// Everything about technicians. Applications, skills, availability and ratings live in the auth service. Searching
/// with readiness, jobs, offers and payments live in the property management service.
class TechnicianRepository {
  TechnicianRepository(this._auth, this._property);

  final ApiClient _auth;
  final ApiClient _property;

  String _id(String s) => Uri.encodeComponent(s);

  // ------------------------------------------------------------------ applying

  Future<TechMeta> meta() async => TechMeta(asMap(await _auth.get('/technician-applications/meta')));

  Future<TechMine> mine() async => TechMine(asMap(await _auth.get('/technician-applications/mine')));

  /// Saves any subset of the form. Fields left out stay as they were.
  Future<TechApplication> save(Map<String, dynamic> fields) async =>
      TechApplication(asMap(await _auth.patch('/technician-applications/mine', body: fields)));

  Future<TechApplication> uploadDocument({required String type, required LocalFile file, String? description}) async {
    final form = FormData.fromMap(<String, dynamic>{
      'type': type,
      'file': await file.toMultipart(),
      if (description != null && description.trim().isNotEmpty) 'description': description.trim(),
    });
    return TechApplication(asMap(await _auth.upload('/technician-applications/mine/documents', form)));
  }

  Future<TechApplication> deleteDocument(String documentId) async =>
      TechApplication(asMap(await _auth.delete('/technician-applications/mine/documents/${_id(documentId)}')));

  Future<Uint8List> downloadMyDocument(String documentId) =>
      _auth.download('/technician-applications/mine/documents/${_id(documentId)}/download');

  Future<TechApplication> submit() async => TechApplication(asMap(await _auth.post('/technician-applications/mine/submit')));

  Future<TechApplication> withdraw() async => TechApplication(asMap(await _auth.post('/technician-applications/mine/withdraw')));

  // ------------------------------------------------------------------ staff review

  Future<TechStats> staffStats() async => TechStats(asMap(await _auth.get('/staff/technician-applications/stats')));

  Future<PageResult<TechApplicationSummary>> staffSearch({
    String? q,
    List<String> statuses = const <String>[],
    String sort = 'oldest',
    int page = 0,
    int size = 20,
  }) async {
    final res = asMap(await _auth.get('/staff/technician-applications', query: <String, dynamic>{
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      if (statuses.isNotEmpty) 'status': statuses.join(','),
      'sort': sort,
      'page': page,
      'size': size,
    }));
    return PageResult<TechApplicationSummary>(
      content: mapList(res['content']).map(TechApplicationSummary.new).toList(),
      page: intOr(res['page']),
      totalPages: intOr(res['totalPages']),
      totalElements: intOr(res['totalElements']),
    );
  }

  Future<TechStaffApplication> staffGet(String id) async =>
      TechStaffApplication(asMap(await _auth.get('/staff/technician-applications/${_id(id)}')));

  /// START_REVIEW, REQUEST_INFO, REJECT or APPROVE.
  Future<TechStaffApplication> decide(String id, String decision, {String? message, String? internalNote}) async =>
      TechStaffApplication(asMap(await _auth.post(
        '/staff/technician-applications/${_id(id)}/decision',
        body: compact(<String, dynamic>{'decision': decision, 'message': message, 'internalNote': internalNote}),
      )));

  Future<Uint8List> downloadStaffDocument(String id, String documentId) =>
      _auth.download('/staff/technician-applications/${_id(id)}/documents/${_id(documentId)}/download');

  // ------------------------------------------------------------------ my technician profile

  Future<MyTechnician> me() async => MyTechnician(asMap(await _auth.get('/technicians/me')));

  Future<MyTechnician> updateProfile(Map<String, dynamic> fields) async =>
      MyTechnician(asMap(await _auth.patch('/technicians/me', body: fields)));

  Future<MyTechnician> addSkill(TechSkill skill) async =>
      MyTechnician(asMap(await _auth.post('/technicians/me/skills', body: skill.toJson())));

  Future<MyTechnician> removeSkill(String name) async =>
      MyTechnician(asMap(await _auth.delete('/technicians/me/skills', query: <String, dynamic>{'name': name})));

  Future<MyTechnician> setAvailability(String status, {String? note}) async =>
      MyTechnician(asMap(await _auth.put('/technicians/me/availability', body: <String, dynamic>{'status': status, 'note': note})));

  Future<MyTechnician> shareLocation(double latitude, double longitude) async => MyTechnician(
      asMap(await _auth.put('/technicians/me/location', body: <String, dynamic>{'latitude': latitude, 'longitude': longitude})));

  Future<MyTechnician> stopSharingLocation() async => MyTechnician(asMap(await _auth.delete('/technicians/me/location')));

  // ------------------------------------------------------------------ finding technicians

  Future<PageResult<TechnicianCard>> search({
    String? category,
    String? q,
    double? lat,
    double? lng,
    double? maxKm,
    bool availableOnly = false,
    bool inServiceAreaOnly = false,
    double? minRating,
    String? sort,
    int page = 0,
    int size = 20,
  }) async {
    final res = asMap(await _property.get('/api/v1/technicians/search', query: <String, dynamic>{
      if (category != null && category.isNotEmpty) 'category': category,
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      if (lat != null && lng != null) ...<String, dynamic>{'lat': lat, 'lng': lng},
      if (maxKm != null) 'maxKm': maxKm,
      if (availableOnly) 'availableOnly': true,
      if (inServiceAreaOnly) 'inServiceAreaOnly': true,
      if (minRating != null) 'minRating': minRating,
      if (sort != null && sort.isNotEmpty) 'sort': sort,
      'page': page,
      'size': size,
    }));
    return PageResult<TechnicianCard>(
      content: mapList(res['content']).map(TechnicianCard.new).toList(),
      page: intOr(res['page']),
      totalPages: intOr(res['totalPages']),
      totalElements: intOr(res['totalElements']),
    );
  }

  Future<TechnicianDetail> technician(String userId, {double? lat, double? lng}) async =>
      TechnicianDetail(asMap(await _property.get('/api/v1/technicians/${_id(userId)}', query: <String, dynamic>{
        if (lat != null && lng != null) ...<String, dynamic>{'lat': lat, 'lng': lng},
      })));

  // ------------------------------------------------------------------ jobs

  Future<JobModel> createJob({
    required String technicianId,
    required String category,
    required String title,
    String? description,
    String urgency = 'NORMAL',
    DateTime? preferredAt,
    double? budget,
    String? maintenanceId,
    String? propertyId,
    String? rentalUnitId,
    String? address,
    double? latitude,
    double? longitude,
  }) async =>
      JobModel(asMap(await _property.post('/api/v1/technician-jobs', body: compact(<String, dynamic>{
        'technicianId': technicianId,
        'category': category,
        'title': title,
        'description': description,
        'urgency': urgency,
        'preferredAt': preferredAt?.toIso8601String(),
        'budget': budget,
        'maintenanceId': maintenanceId,
        'propertyId': propertyId,
        'rentalUnitId': rentalUnitId,
        'address': address,
        'latitude': latitude,
        'longitude': longitude,
      }))));

  /// [as] is `technician` or `customer`. Newest first.
  Future<List<JobModel>> jobs({String? as, String? status}) async =>
      mapList(await _property.get('/api/v1/technician-jobs', query: <String, dynamic>{
        if (as != null) 'as': as,
        if (status != null) 'status': status,
      })).map(JobModel.new).toList();

  Future<JobModel> job(String id) async => JobModel(asMap(await _property.get('/api/v1/technician-jobs/${_id(id)}')));

  Future<TechDashboard> dashboard() async => TechDashboard(asMap(await _property.get('/api/v1/technician-jobs/dashboard')));

  Future<CustomerSummary> customerSummary() async =>
      CustomerSummary(asMap(await _property.get('/api/v1/technician-jobs/summary')));

  Future<JobModel> offer(String id, double amount, {String? message}) async => JobModel(asMap(await _property.post(
      '/api/v1/technician-jobs/${_id(id)}/offers',
      body: compact(<String, dynamic>{'amount': amount, 'message': message}))));

  Future<JobModel> acceptOffer(String id) async =>
      JobModel(asMap(await _property.post('/api/v1/technician-jobs/${_id(id)}/offers/accept')));

  Future<JobModel> decline(String id, {String? reason}) async => JobModel(asMap(
      await _property.post('/api/v1/technician-jobs/${_id(id)}/decline', body: compact(<String, dynamic>{'reason': reason}))));

  Future<JobModel> cancel(String id, {String? reason}) async => JobModel(asMap(
      await _property.post('/api/v1/technician-jobs/${_id(id)}/cancel', body: compact(<String, dynamic>{'reason': reason}))));

  Future<JobModel> start(String id) async => JobModel(asMap(await _property.post('/api/v1/technician-jobs/${_id(id)}/start')));

  Future<JobModel> done(String id, {String? note}) async => JobModel(asMap(
      await _property.post('/api/v1/technician-jobs/${_id(id)}/done', body: compact(<String, dynamic>{'note': note}))));

  Future<JobModel> pay(String id) async => JobModel(asMap(await _property.post('/api/v1/technician-jobs/${_id(id)}/pay')));

  Future<JobModel> rate(String id, int stars, {String? comment}) async => JobModel(asMap(await _property.post(
      '/api/v1/technician-jobs/${_id(id)}/rate',
      body: compact(<String, dynamic>{'stars': stars, 'comment': comment}))));
}
