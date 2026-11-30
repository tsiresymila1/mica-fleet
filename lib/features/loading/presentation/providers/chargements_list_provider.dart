import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/di/providers.dart';
import 'chargement_detail_provider.dart' show SyncEtat, syncEtatFrom;
import '../../../auth/presentation/providers/auth_provider.dart';

/// Ligne d'historique : un LOT (unité de traçabilité et de score).
class LotListItem {
  final String id; // ex. MICA-2026-0007-L1
  final String sessionId;
  final String mineId;
  final String mineName;
  final String? depotName;
  final double? tonnage;
  final DateTime date;
  final String statut; // en_cours / arrive
  final int? score;
  final bool arrive;
  final SyncEtat sync;
  final String validationStatus;
  final String? validationReason;
  final String? serverReference;
  final bool remoteOnly;
  final String? plate;
  final String? mineLocation;
  final double? grossWeight;
  final double? netWeight;

  /// Pourcentage du brut calculé par le serveur (`weighing_data.coefficient`).
  final double? coefficient;
  const LotListItem({
    required this.id,
    required this.sessionId,
    required this.mineId,
    required this.mineName,
    this.depotName,
    required this.tonnage,
    required this.date,
    required this.statut,
    required this.score,
    required this.arrive,
    required this.sync,
    required this.validationStatus,
    required this.validationReason,
    required this.serverReference,
    required this.remoteOnly,
    this.plate,
    this.mineLocation,
    this.grossWeight,
    this.netWeight,
    this.coefficient,
  });

  /// Vrai une fois la pesée faite (brut > 0).
  bool get weighed => (grossWeight ?? 0) > 0 && netWeight != null;
}

String normalizeValidationStatus(String status) {
  return switch (status.trim().toLowerCase()) {
    'pending' => 'pending',
    'draft' => 'pending',
    'in_progress' || 'en_cours' => 'pending',
    'validated' || 'validé' || 'valide' => 'validated',
    'rejected' || 'rejeté' || 'rejete' => 'rejected',
    _ => 'pending',
  };
}

/// Historique des lots (plus récent d'abord), avec score.
final lotsListProvider = FutureProvider.autoDispose<List<LotListItem>>((
  ref,
) async {
  final supplierId = ref.watch(authControllerProvider)?.id;
  if (supplierId == null) {
    return [];
  }

  final db = ref.watch(dbProvider);
  final sessions = await (db.select(
    db.chargements,
  )..where((t) => t.fournisseurId.equals(supplierId))).get();
  if (sessions.isEmpty) {
    return [];
  }
  final sessionIds = sessions.map((s) => s.id).toSet();
  final dates = {for (final s in sessions) s.id: s.dateCreation};
  final allLots = await db.select(db.lots).get();
  final lots = allLots
      .where((lot) => sessionIds.contains(lot.sessionId))
      .toList();
  final mines = await db.select(db.mines).get();
  final mineNames = {for (final mine in mines) mine.id: mine.nom};
  final depots = await db.select(db.depots).get();
  final depotNames = {for (final depot in depots) depot.id: depot.nom};
  final items = <LotListItem>[];
  for (final l in lots) {
    final arr = await (db.select(
      db.arriveesDepot,
    )..where((t) => t.lotId.equals(l.id))).getSingleOrNull();
    final op =
        await (db.select(db.syncQueue)..where(
              (t) => t.entityId.equals(l.id) & t.entityType.equals('lot'),
            ))
            .getSingleOrNull();
    items.add(
      LotListItem(
        id: l.id,
        sessionId: l.sessionId,
        mineId: l.mineId,
        mineName: mineNames[l.mineId] ?? l.mineId,
        depotName: arr?.depotId == null
            ? null
            : depotNames[arr!.depotId] ?? arr.depotId,
        tonnage: l.quantiteEstimee,
        date: dates[l.sessionId] ?? DateTime.fromMillisecondsSinceEpoch(0),
        statut: l.statut,
        // Le badge n'affiche que le score canonique reçu par GET tracking.
        score: l.score,
        arrive: arr != null,
        sync: l.remoteOnly
            ? SyncEtat.synchronise
            : syncEtatFrom(op?.status, l.photosUploaded),
        validationStatus: normalizeValidationStatus(l.validationStatus),
        validationReason: l.validationReason,
        serverReference: l.serverReference,
        remoteOnly: l.remoteOnly,
        plate: l.plaqueDepart,
        mineLocation: l.mineAdministrativeLocation,
        grossWeight: l.weighingGross,
        netWeight: l.weighingNet,
        coefficient: l.weighingCoefficient,
      ),
    );
  }
  items.sort((first, second) {
    final byDate = second.date.compareTo(first.date);
    return byDate != 0 ? byDate : first.id.compareTo(second.id);
  });
  return items;
});

/// Lots visibles par l'agent connecté et rattachés à une mine canonique.
final lotsForMineProvider = FutureProvider.autoDispose
    .family<List<LotListItem>, String>((ref, mineId) async {
      final lots = await ref.watch(lotsListProvider.future);
      return lots.where((lot) => lot.mineId == mineId).toList();
    });
