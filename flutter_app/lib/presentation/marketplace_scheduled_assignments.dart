part of '../main.dart';

// Preview only: do not surface reservations before the financial bridge is validated.
const _marketplacePrivateReservationsEnabled = bool.fromEnvironment(
  'TUKTUK_PRIVATE_RESERVATIONS_ENABLED',
);

/// This screen reads only the signed-in driver's private reservations. It is
/// loaded on demand, separate from the live jobs poller and the GPS lifecycle.
class MarketplaceScheduledAssignmentsScreen extends StatefulWidget {
  const MarketplaceScheduledAssignmentsScreen({
    super.key,
    required this.loadAssignments,
    required this.respond,
    this.confirmCommercial,
    this.targetId,
    this.confirmedOnly = false,
    this.pendingOnly = false,
  });

  final Future<List<Map<String, dynamic>>> Function() loadAssignments;
  final Future<void> Function(String id, bool accept) respond;
  final Future<void> Function(String id)? confirmCommercial;
  final String? targetId;
  final bool confirmedOnly;
  final bool pendingOnly;

  @override
  State<MarketplaceScheduledAssignmentsScreen> createState() =>
      _MarketplaceScheduledAssignmentsScreenState();
}

class _MarketplaceScheduledAssignmentsScreenState
    extends State<MarketplaceScheduledAssignmentsScreen> {
  List<Map<String, dynamic>> _assignments = const [];
  bool _loading = false;
  bool _loadFailed = false;
  bool _responding = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final records = await widget.loadAssignments();
      if (!mounted) return;
      setState(() => _assignments = records.where((item) {
        if (widget.targetId != null) return item['id'] == widget.targetId;
        if (widget.confirmedOnly) return item['status'] == 'accepted';
        return !widget.pendingOnly || item['status'] == 'pending';
      }).toList());
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadFailed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _respond(String id, bool accept, {bool commercial = false}) async {
    if (_responding || _loading || _loadFailed) return;
    setState(() => _responding = true);
    try {
      if (accept && commercial) {
        final confirm = widget.confirmCommercial;
        if (confirm == null) throw StateError('Confirmación comercial no disponible.');
        await confirm(id);
      } else {
        await widget.respond(id, accept);
      }
      if (!mounted) return;
      // Solo una lectura confirmada por el servidor cambia el estado visible.
      await _refresh();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No se pudo confirmar tu respuesta. Actualiza y vuelve a intentarlo.'),
      ));
      unawaited(_refresh());
    } finally {
      if (mounted) setState(() => _responding = false);
    }
  }

  String _pickupLabel(Map<String, dynamic> item) {
    final cuba = _marketText(item['pickup_local']);
    if (cuba != null) {
      final parsed = DateTime.tryParse(cuba);
      const days = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
      return parsed == null ? '$cuba · hora de Cuba' : '${days[parsed.weekday - 1]} · $cuba · hora de Cuba';
    }
    return 'Hora de Cuba no disponible. Actualiza los datos de la reserva.';
  }

  Widget _reservation(Map<String, dynamic> item) {
    final id = _marketText(item['id']);
    final status = _marketText(item['status']);
    final statusLabel = switch (status) {
      'pending' => 'Pendiente de confirmar',
      'accepted' => 'Confirmada',
      'rejected' => 'Rechazada',
      'expired' => 'Vencida',
      'cancelled' => 'Cancelada',
      _ => 'Estado no disponible',
    };
    final price = _marketInt(item['price_cup']);
    final notes = _marketText(item['notes']);
    final commercial = item['commercial_mode'] == true;
    final commercialReady = item['commercial_ready'] == true;
    final canAccept = !commercial ||
        (commercialReady && widget.confirmCommercial != null);
    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(statusLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('Recogida: ${_marketText(item['origin_text']) ?? 'Sin dirección'}'),
            Text('Destino: ${_marketText(item['destination_text']) ?? 'Sin dirección'}'),
            Text(_pickupLabel(item)),
            if (price > 0) Text('$price CUP'),
            if (notes != null) Text(notes),
            if (id != null && status == 'pending' && commercial && !commercialReady)
              const Text('La agencia todavía debe confirmar los datos del viaje.'),
            if (id != null && status == 'pending')
              Wrap(
                spacing: 12,
                children: [
                  FilledButton(
                    key: ValueKey('scheduled-accept-$id'),
                    onPressed: _responding || _loading || _loadFailed || !canAccept
                        ? null
                        : () => unawaited(_respond(id, true, commercial: commercial)),
                    child: const Text('Aceptar reserva'),
                  ),
                  TextButton(
                    key: ValueKey('scheduled-reject-$id'),
                    onPressed: _responding || _loading || _loadFailed
                        ? null
                        : () => unawaited(_respond(id, false)),
                    child: const Text('Rechazar'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.confirmedOnly ? 'Programados' : 'Carreras asignadas'),
      actions: [
        IconButton(
          tooltip: 'Actualizar reservas',
          onPressed: _loading || _responding ? null : () => unawaited(_refresh()),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_loading) const LinearProgressIndicator(),
          if (_loadFailed)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('No se pudieron cargar tus reservas. Actualiza para reintentar.'),
            ),
          if (!_loading && !_loadFailed && _assignments.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('No tienes reservas asignadas por la agencia.'),
            ),
          for (final item in _assignments) ...[
            _reservation(item),
            const SizedBox(height: 12),
          ],
        ],
      ),
    ),
  );
}
