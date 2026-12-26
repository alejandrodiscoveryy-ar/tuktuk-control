part of '../main.dart';

// Preview only: do not surface reservations before the financial bridge is validated.
const _marketplacePrivateReservationsEnabled = bool.fromEnvironment(
  'TUKTUK_PRIVATE_RESERVATIONS_ENABLED',
);

/// This screen reads only the signed-in driver's private reservations. It is
/// loaded on demand, separate from the live jobs poller and the GPS lifecycle.
class MarketplaceScheduledManualFinishPolicy {
  const MarketplaceScheduledManualFinishPolicy({
    required this.allowed,
    required this.wait,
  });

  final bool allowed;

  /// Difference derived from the server's own timestamps, not the phone clock.
  final Duration wait;

  static MarketplaceScheduledManualFinishPolicy? fromMap(
    Map<String, dynamic> map,
  ) {
    final eligibleAt = _marketDate(map['eligible_at']);
    final serverNow = _marketDate(map['server_now']);
    if (eligibleAt == null || serverNow == null || map['allowed'] is! bool) {
      return null;
    }
    final wait = eligibleAt.difference(serverNow);
    if (map['allowed'] == true) {
      if (wait > Duration.zero) return null;
      return const MarketplaceScheduledManualFinishPolicy(
        allowed: true,
        wait: Duration.zero,
      );
    }
    if (wait <= Duration.zero) return null;
    return MarketplaceScheduledManualFinishPolicy(allowed: false, wait: wait);
  }
}

/// This action does not change pickup or GPS history. The backend decides
/// whether the assigned driver can explicitly attest to a completed ride.
class MarketplaceScheduledManualFinishButton extends StatefulWidget {
  const MarketplaceScheduledManualFinishButton({
    required this.loadPolicy,
    required this.onFinish,
    required this.busy,
    super.key,
  });

  final Future<MarketplaceScheduledManualFinishPolicy?> Function() loadPolicy;
  final VoidCallback onFinish;
  final bool busy;

  @override
  State<MarketplaceScheduledManualFinishButton> createState() =>
      _MarketplaceScheduledManualFinishButtonState();
}

class _MarketplaceScheduledManualFinishButtonState
    extends State<MarketplaceScheduledManualFinishButton> {
  Timer? _eligibilityTimer;
  MarketplaceScheduledManualFinishPolicy? _policy;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    MarketplaceScheduledManualFinishPolicy? policy;
    try {
      policy = await widget.loadPolicy();
    } catch (_) {
      // Missing deployment, unavailable route or uncertain access: fail closed.
    }
    if (!mounted) return;
    setState(() => _policy = policy);
    _eligibilityTimer?.cancel();
    if (policy != null && !policy.allowed) {
      // Re-confirm server eligibility after the expected time, even if the
      // phone clock was changed. Cap delayed refresh for suspended web tabs.
      final delay = policy.wait > const Duration(hours: 1)
          ? const Duration(hours: 1)
          : policy.wait + const Duration(seconds: 1);
      _eligibilityTimer = Timer(delay, () => unawaited(_refresh()));
    }
  }

  @override
  void dispose() {
    _eligibilityTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final policy = _policy;
    if (policy == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('work-map-private-manual-finish'),
            onPressed: policy.allowed && !widget.busy ? widget.onFinish : null,
            icon: const Icon(Icons.check_circle_outline_rounded),
            label: const Text('Finalizar carrera'),
          ),
          if (!policy.allowed)
            Text(
              'Disponible al terminar el tiempo previsto de la reserva.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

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
    final tone = switch (status) {
      'accepted' => _bookingMint,
      'pending' => _bookingGold,
      'rejected' || 'cancelled' => _bookingCoral,
      _ => Colors.white70,
    };
    final instant = _reservationInstant(item);
    final local = _marketText(item['pickup_local']);
    final date = local == null ? null : DateTime.tryParse(local);
    final locked = _responding || _loading || _loadFailed;
    final pickup = _bookingPoint(item, 'origin');
    final destination = _bookingPoint(item, 'destination');
    final driverId = _marketText(item['driver_id']);
    final current = status == 'pending' || status == 'accepted';
    final canPreview = current && pickup != null && destination != null &&
        driverId != null && (pickup.lat != destination.lat || pickup.lon != destination.lon);
    void openMap() {
      if (!canPreview || locked) return;
      unawaited(Navigator.of(context).push<void>(MaterialPageRoute<void>(
        builder: (_) => _BookingRouteScreen(
          pickup: pickup,
          destination: destination,
          driverId: driverId,
          price: price,
          vehicle: _marketText(item['vehicle_code']),
        ),
      )));
    }
    Widget stop(String label, String field, Color color) => Row(children: [
      Icon(Icons.radio_button_checked, size: 16, color: color),
      const SizedBox(width: 10),
      Expanded(child: Text('$label: ${_marketText(item[field]) ?? "Sin dirección"}',
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16))),
    ]);
    Widget stamp(IconData icon, String value) => DecoratedBox(
      decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(10)),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: _bookingGold, size: 18),
          const SizedBox(width: 6),
          Flexible(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w700))),
        ])),
    );
    return _BookingSurface(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            excludeFromSemantics: true,
            onTap: canPreview && !locked ? openMap : null,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Reserva de agencia', style: TextStyle(
                color: _bookingGold, fontSize: 12, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Wrap(spacing: 10, runSpacing: 6, alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(statusLabel, style: TextStyle(color: tone, fontWeight: FontWeight.w800)),
                  if (price > 0) Text('$price CUP', style: const TextStyle(color: _bookingMint,
                    fontSize: 24, fontWeight: FontWeight.w900)),
                ]),
              const SizedBox(height: 12),
              if (date == null)
                Text(_pickupLabel(item))
              else
                Semantics(container: true, label: _pickupLabel(item), excludeSemantics: true,
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    stamp(Icons.calendar_today_rounded,
                      '${_pickupLabel(item).split(" · ").first} ${date.day}/${date.month}/${date.year}'),
                    stamp(Icons.access_time_rounded,
                      '${date.hour.toString().padLeft(2, "0")}:${date.minute.toString().padLeft(2, "0")} · Cuba'),
                  ])),
              if (status == 'accepted' && instant != null) ...[
                const SizedBox(height: 8),
                _BookingClock(instant),
              ],
              const SizedBox(height: 12),
              stop('Recogida', 'origin_text', _bookingMint),
              Padding(padding: const EdgeInsets.only(left: 7, top: 2, bottom: 2),
                child: Align(alignment: Alignment.centerLeft,
                  child: Container(width: 2, height: 18, color: Colors.white38))),
              stop('Destino', 'destination_text', _bookingCoral),
            ]),
          ),
          if (canPreview)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: ValueKey('scheduled-map-$id'),
                onPressed: locked ? null : openMap,
                icon: const Icon(Icons.route_rounded),
                label: const Text('Ver recorrido en el mapa'),
                style: TextButton.styleFrom(foregroundColor: _bookingGold,
                  minimumSize: const Size(0, 48)),
              ),
            )
          else if (current)
            const Padding(padding: EdgeInsets.only(top: 8),
              child: Text('Faltan puntos válidos para mostrar el recorrido.',
                style: TextStyle(color: Colors.white70))),
          if (notes != null) ...[
            const Divider(height: 26, color: Colors.white24),
            const Text('Indicaciones de la agencia',
              style: TextStyle(color: _bookingGold, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(notes),
          ],
          if (id != null && status == 'pending') ...[
            const SizedBox(height: 16),
            if (commercial && !commercialReady)
              const Padding(padding: EdgeInsets.only(bottom: 10),
                child: Text('La agencia todavía debe confirmar los datos del viaje.',
                  style: TextStyle(color: _bookingGold))),
            FilledButton(
              key: ValueKey('scheduled-accept-$id'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 50),
                backgroundColor: _bookingMint, foregroundColor: const Color(0xFF092722),
                disabledForegroundColor: Colors.white70, disabledBackgroundColor: Colors.white12),
              onPressed: locked || !canAccept ? null
                  : () => unawaited(_respond(id, true, commercial: commercial)),
              child: const Text('Aceptar reserva', textAlign: TextAlign.center),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              key: ValueKey('scheduled-reject-$id'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48),
                foregroundColor: _bookingCoral, side: const BorderSide(color: _bookingCoral)),
              onPressed: locked ? null : () => unawaited(_respond(id, false)),
              child: const Text('Rechazar'),
            ),
          ],
        ]),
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

/// The accepted reservation is linked to its real job by the server.
@visibleForTesting
String? marketplaceScheduledJobHavanaLabel(
  String jobId, List<Map<String, dynamic>>? rows,
) {
  final row = marketplaceAcceptedReservationForJob(jobId, rows);
  final local = _marketText(row?['pickup_local']);
  if (local == null) return null;
  final date = DateTime.tryParse(local);
  if (date == null || date.isUtc) return null;
  return '${DateFormat('dd/MM/yyyy · HH:mm').format(date)} · Cuba';
}

@visibleForTesting
Map<String, dynamic>? marketplaceAcceptedReservationForJob(
  String jobId, List<Map<String, dynamic>>? rows,
) {
  if (rows == null) return null;
  for (final row in rows) {
    if (row['market_job_id'] == jobId && row['status'] == 'accepted') {
      return row;
    }
  }
  return null;
}

// Use the server's instant for elapsed time and pickup_local for display.
DateTime? _reservationInstant(Map<String, dynamic> row) {
  final value = DateTime.tryParse(row['pickup_at']?.toString() ?? '');
  return value != null && value.isUtc ? value : null;
}

const _bookingGold = Color(0xFFFFCF79);
const _bookingMint = Color(0xFF51E6BD);
const _bookingBlue = Color(0xFF8BCCFF);
const _bookingCoral = Color(0xFFFFA69D);

class _BookingSurface extends StatelessWidget {
  const _BookingSurface({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);
    return Material(
      color: const Color(0xFF10232F),
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      elevation: 5,
      shadowColor: Colors.black54,
      child: Ink(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color(0xFF193643), Color(0xFF101C29)],
          ),
          borderRadius: radius,
          border: Border.all(color: _bookingGold.withValues(alpha: .32)),
        ),
        child: InkWell(
          onTap: onTap,
          child: Stack(children: [
            const Positioned(right: -14, top: -16, child: IgnorePointer(
              child: ExcludeSemantics(child: Icon(Icons.calendar_month_rounded,
                size: 106, color: Color(0x0EFFFFFF))),
            )),
            DefaultTextStyle.merge(style: const TextStyle(color: Colors.white), child: child),
          ]),
        ),
      ),
    );
  }
}

class _BookingClock extends StatefulWidget {
  const _BookingClock(this.at);
  final DateTime at;
  @override
  State<_BookingClock> createState() => _BookingClockState();
}

class _BookingClockState extends State<_BookingClock> {
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(_BookingClock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.at != widget.at) _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    final ms = widget.at.difference(DateTime.now()).inMilliseconds;
    if (ms <= 0) return;
    _timer = Timer(Duration(milliseconds: (ms - 1) % 60000 + 1), () {
      if (!mounted) return;
      setState(() {});
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mins = (widget.at.difference(DateTime.now()).inMilliseconds / 60000).ceil();
    if (mins <= 0) return const SizedBox.shrink();
    final soon = mins <= 30;
    final label = mins < 60 ? '$mins min' : '${mins ~/ 60} h ${mins % 60} min';
    return Text('${soon ? "Próxima" : "Recogida"} · en $label',
      style: TextStyle(color: soon ? _bookingBlue : _bookingMint,
        fontWeight: FontWeight.w700));
  }
}

class _BookingShortcut extends StatelessWidget {
  const _BookingShortcut({super.key, required this.count, required this.onTap, this.compact = false});
  final int? count;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final pending = count ?? 0;
    return Semantics(
      label: compact ? 'Carreras asignadas' : null,
      child: _BookingSurface(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero : const Duration(milliseconds: 280),
              transitionBuilder: (child, animation) => ScaleTransition(
                scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
                child: child),
              child: Badge(
                key: ValueKey(pending),
                isLabelVisible: pending > 0,
                backgroundColor: _bookingGold,
                textColor: const Color(0xFF10232F),
                label: Text(pending > 99 ? '99+' : '$pending'),
                child: const Icon(Icons.event_available_rounded, color: _bookingGold, size: 26),
              ),
            ),
            if (!compact) ...[
              const SizedBox(width: 13),
              const Flexible(child: Text('Carreras asignadas', maxLines: 2,
                overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800))),
              const Icon(Icons.chevron_right_rounded, color: _bookingGold, size: 20),
            ],
          ]),
        ),
      ),
    );
  }
}

class _BookingAgenda extends StatelessWidget {
  const _BookingAgenda({super.key, required this.rows, required this.failed,
    required this.open, required this.retry});
  final List<Map<String, dynamic>>? rows;
  final bool failed;
  final void Function(bool confirmed) open;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) {
    final pending = rows?.where((r) => r['status'] == 'pending').length;
    final accepted = rows?.where((r) => r['status'] == 'accepted').toList() ?? [];
    final now = DateTime.now();
    final upcoming = accepted.map(_reservationInstant).whereType<DateTime>()
        .where((at) => at.isAfter(now)).toList()..sort();
    Widget line(String label, int count, Color color, IconData icon, bool confirmed) =>
      ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        leading: Icon(icon, color: color),
        minLeadingWidth: 24,
        horizontalTitleGap: 10,
        title: Text('$label · $count', style: TextStyle(color: color, fontWeight: FontWeight.w800)),
        subtitle: confirmed && upcoming.isNotEmpty ? _BookingClock(upcoming.first) : null,
        trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white70),
        onTap: () => open(confirmed),
      );
    return _BookingSurface(child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(padding: EdgeInsets.fromLTRB(16, 16, 16, 6),
          child: Text('Reservas de la agencia', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
        if (failed)
          TextButton(onPressed: retry, child: const Text('Sin conexión con la agenda · Reintentar',
            style: TextStyle(color: _bookingGold)))
        else if (pending == null)
          const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator())
        else ...[
          line('Pendientes', pending, _bookingGold, Icons.schedule_rounded, false),
          const Divider(height: 1, color: Colors.white12),
          line('Confirmadas', accepted.length, _bookingMint, Icons.check_circle_outline, true),
        ],
      ],
    ));
  }
}

// Private offers do not have a live job yet. Only ask for geometry on tap.
// Never use the preview price, start location tracking or create a ride.
MarketplaceMapPoint? _bookingPoint(Map<String, dynamic> row, String prefix) {
  final lat = double.tryParse(row['${prefix}_lat']?.toString() ?? '');
  final lon = double.tryParse(row['${prefix}_lng']?.toString() ?? '');
  if (lat == null || lon == null || !lat.isFinite || !lon.isFinite ||
      lat < 18 || lat > 24.5 || lon < -85.5 || lon > -73) {
    return null;
  }
  return MarketplaceMapPoint(
    label: _marketText(row['${prefix}_text']) ?? 'Sin dirección',
    lat: lat,
    lon: lon,
  );
}

/// A route preview only supplies road geometry and estimated travel time.
/// The fixed fare and commercial confirmation always come from the reservation.
@visibleForTesting
MarketplaceRoutePath? marketplaceReservationPath(MarketplaceRouteQuote result) {
  if (result.routePoints.length < 2 ||
      result.routePoints.any((p) => !p.lat.isFinite || !p.lon.isFinite ||
          p.lat.abs() > 90 || p.lon.abs() > 180) ||
      !result.distanceKm.isFinite || result.distanceKm <= 0 ||
      result.durationSeconds <= 0) {
    return null;
  }
  return MarketplaceRoutePath(
    points: result.routePoints,
    distanceKm: result.distanceKm,
    durationSeconds: result.durationSeconds,
  );
}

class _BookingRouteScreen extends StatefulWidget {
  const _BookingRouteScreen({
    required this.pickup,
    required this.destination,
    required this.driverId,
    required this.price,
    required this.vehicle,
  });

  final MarketplaceMapPoint pickup;
  final MarketplaceMapPoint destination;
  final String driverId;
  final int price;
  final String? vehicle;

  @override
  State<_BookingRouteScreen> createState() => _BookingRouteScreenState();
}

class _BookingRouteScreenState extends State<_BookingRouteScreen> {
  MarketplaceMapVisualConfiguration? _config;
  MarketplaceRoutePath? _path;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!_loading) setState(() => _loading = true);
    try {
      final client = Supabase.instance.client;
      bool active() => mounted && client.auth.currentUser?.id == widget.driverId;
      if (!active()) return;
      final maps = MarketplaceMapService(client);
      final config = _config ?? await maps.runtimeVisualConfiguration();
      if (!active() || config == null || !config.token.startsWith('pk.')) return;
      // Web uses the same vector renderer as the normal driver map.
      // Android retains the lightweight raster preview for GPU compatibility.
      if (kIsWeb) mbx.MapboxOptions.setAccessToken(config.token);
      setState(() => _config = config);
      final result = await maps.route(
        origin: widget.pickup,
        destination: widget.destination,
        pricing: {
          'service_code': 'passenger',
          'vehicle_category_code': widget.vehicle,
        },
      ).timeout(const Duration(seconds: 15));
      if (!active()) return;
      setState(() => _path = marketplaceReservationPath(result));
    } catch (_) {
      // Keep the two real pins. A straight line would imply a valid route.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = _config;
    final path = _path;
    final height = MediaQuery.sizeOf(context).height;
    Widget address(String label, MarketplaceMapPoint point, Color color) =>
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.location_on_rounded, color: color, size: 22),
            const SizedBox(width: 8),
            Expanded(child: Text('$label: ${point.label}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Recorrido de la reserva')),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: config == null
                ? Center(child: _loading
                    ? const CircularProgressIndicator()
                    : const Text('Mapa no disponible'))
                : kIsWeb
                    ? MarketplaceDriverVectorMap(
                        pickup: widget.pickup,
                        destination: widget.destination,
                        driver: null,
                        toPickup: null,
                        toDestination: path,
                        goingToPickup: false,
                        reservationPreview: true,
                        stylePath: config.stylePath,
                        idleCenter: widget.pickup.latLng,
                        idleZoom: 14,
                      )
                    : MarketplaceDriverRasterMap(
                    key: ValueKey(path != null),
                    frameRoute: true,
                    pickup: widget.pickup,
                    destination: widget.destination,
                    driver: null,
                    toPickup: null,
                    toDestination: path,
                    goingToPickup: false,
                    configuration: config,
                    stylePath: config.stylePath,
                    idleCenter: widget.pickup.latLng,
                    idleZoom: 14,
                  ),
          ),
          if (_loading) const LinearProgressIndicator(),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: height * .4),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: _BookingSurface(child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Wrap(spacing: 12, runSpacing: 6, alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center, children: [
                    if (path != null)
                      Text('${path.distanceKm.toStringAsFixed(2).replaceAll(".", ",")} km · '
                          '${max(1, (path.durationSeconds / 60).ceil())} min aprox.',
                        style: const TextStyle(color: _bookingGold, fontSize: 17, fontWeight: FontWeight.w800))
                    else if (_loading)
                      const Text('Buscando recorrido…')
                    else
                      TextButton.icon(
                        onPressed: _load,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Reintentar recorrido'),
                        style: TextButton.styleFrom(foregroundColor: _bookingGold),
                      ),
                    if (widget.price > 0)
                      Text('${widget.price} CUP', style: const TextStyle(
                        color: _bookingMint, fontSize: 20, fontWeight: FontWeight.w900)),
                  ]),
                  if (!_loading && path == null && config != null)
                    const Text('No se pudo calcular la ruta. Se muestran los dos puntos.'),
                  address('Recogida', widget.pickup, _bookingMint),
                  address('Destino', widget.destination, _bookingCoral),
                ]),
              )),
            ),
          ),
        ]),
      ),
    );
  }
}
