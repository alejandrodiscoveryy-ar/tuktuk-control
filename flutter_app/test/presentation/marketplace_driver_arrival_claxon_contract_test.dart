import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final src = File('lib/presentation/marketplace_jobs.dart').readAsStringSync();
  final card = File('lib/presentation/marketplace_assigned_job_card.dart').readAsStringSync();
  test('Claxon y comienzo explícito comparten la misma acción en mapa y ficha', () {
    expect(src, contains("'mark_pickup' => 'Tocar claxon'"));
    expect(src, contains("'start_service' => 'Iniciar servicio'"));
    expect(src, contains('if (canFinish || canNotify || canStartService)'));
    expect(src, contains('_marketplaceJobPrimaryAction(job) != null'));
    expect(card, contains('_marketplaceJobPrimaryLabel(job)'));
    expect(src, contains("if (_marketplaceJobCanStartService(job)) return 'start_service';"));
    expect(src, contains('_ensureEnRouteInternally(job)'));
    expect(src, isNot(contains("'Salir hacia el cliente'")));
    expect(src, contains("action == 'mark_pickup'"));
  });
  test('La calificación se ofrece solo después de iniciar el servicio', () {
    final start = src.indexOf('bool _marketplaceJobCanFinish(MarketplaceJob job)');
    final end = src.indexOf('bool _marketplaceJobCanStartService',start);
    final finish = src.substring(start,end);
    expect(finish, contains("job.status == 'in_progress'"));
    expect(finish, isNot(contains("job.status == 'pickup'")));
    expect(src, contains("job.status == 'pickup'"));
    expect(src, contains("'confirm-start-service'"));
    final auto = src.substring(src.indexOf('Future<void> _ensureEnRouteInternally'),src.indexOf('Future<void> _refreshAfterJobMutation'));
    expect(auto, isNot(contains("'start_service'")));
  });
}
