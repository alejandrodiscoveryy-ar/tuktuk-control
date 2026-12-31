import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final src = File('lib/presentation/marketplace_jobs.dart').readAsStringSync();
  final card = File('lib/presentation/marketplace_assigned_job_card.dart').readAsStringSync();
  test('Un claxon manual y una acción Finalizar en mapa y ficha, sin pasos intermedios', () {
    expect(src, contains("'mark_pickup' => 'Tocar claxon'"));
    expect(src, contains('if (canFinish || canNotify)'));
    expect(src, contains('_marketplaceJobPrimaryAction(job) != null'));
    expect(card, contains('_marketplaceJobPrimaryLabel(job)'));
    expect(src, contains("if (_marketplaceJobCanClaxon(job)) return 'mark_pickup';"));
    expect(src, contains('_ensureEnRouteInternally(job)'));
    expect(src, isNot(contains("'Iniciar servicio'")));
    expect(src, isNot(contains("'confirm-start-service'")));
    expect(src, isNot(contains("'Salir hacia el cliente'")));
    expect(src, contains("action == 'mark_pickup'"));
  });
  test('Llegada GPS no equivale a abordaje; sólo carrera en curso se finaliza', () {
    final start = src.indexOf('bool _marketplaceJobCanFinish(MarketplaceJob job)');
    final end = src.indexOf('bool _marketplaceJobCanClaxon',start);
    final finish = src.substring(start,end);
    expect(finish, contains("job.status == 'in_progress'"));
    expect(finish, isNot(contains("job.status == 'pickup'")));
    final claxon=src.substring(end,src.indexOf('String? _marketplaceJobPrimaryAction',end));
    expect(claxon, contains("job.status == 'pickup'"));
    final auto = src.substring(src.indexOf('Future<void> _ensureEnRouteInternally'),src.indexOf('Future<void> _refreshAfterJobMutation'));
    expect(auto, isNot(contains("'mark_pickup'")));
    expect(auto, isNot(contains("'start_service'")));
  });
}
