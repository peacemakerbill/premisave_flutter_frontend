import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/technician_models.dart';
import '../data/repositories/technician_repository.dart';
import 'providers.dart';

final technicianRepositoryProvider = Provider<TechnicianRepository>(
  (ref) => TechnicianRepository(ref.watch(apiClientProvider), ref.watch(propertyApiClientProvider)),
);

/// Work types, skill levels, document checklist and limits. Rarely changes, so it is kept for the session.
final technicianMetaProvider = FutureProvider<TechMeta>((ref) => ref.watch(technicianRepositoryProvider).meta());

final myTechnicianApplicationProvider =
    FutureProvider.autoDispose<TechMine>((ref) => ref.watch(technicianRepositoryProvider).mine());

final myTechnicianProvider = FutureProvider.autoDispose<MyTechnician>((ref) => ref.watch(technicianRepositoryProvider).me());

final technicianDashboardProvider =
    FutureProvider.autoDispose<TechDashboard>((ref) => ref.watch(technicianRepositoryProvider).dashboard());

final customerJobSummaryProvider =
    FutureProvider.autoDispose<CustomerSummary>((ref) => ref.watch(technicianRepositoryProvider).customerSummary());

/// Jobs I was given (as a technician) or asked for (as a customer), newest first.
final technicianJobsProvider = FutureProvider.autoDispose.family<List<JobModel>, String>(
  (ref, as) => ref.watch(technicianRepositoryProvider).jobs(as: as),
);

final technicianJobProvider = FutureProvider.autoDispose.family<JobModel, String>(
  (ref, id) => ref.watch(technicianRepositoryProvider).job(id),
);

final technicianDetailProvider = FutureProvider.autoDispose.family<TechnicianDetail, String>(
  (ref, userId) => ref.watch(technicianRepositoryProvider).technician(userId),
);

final technicianStaffStatsProvider =
    FutureProvider.autoDispose<TechStats>((ref) => ref.watch(technicianRepositoryProvider).staffStats());

final technicianStaffApplicationProvider = FutureProvider.autoDispose.family<TechStaffApplication, String>(
  (ref, id) => ref.watch(technicianRepositoryProvider).staffGet(id),
);
