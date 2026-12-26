part of '../main.dart';

/// Web-only callers supply fresh server reads and a claim bound to their
/// selected vehicle. This widget never has a customer address or contact.
class MarketplaceOpenScheduledOffersScreen extends StatefulWidget {
  const MarketplaceOpenScheduledOffersScreen({
    super.key,
    required this.loadOffers,
    required this.claimOffer,
    required this.vehicle,
    required this.onAccepted,
    required this.accessCurrent,
    this.targetId,
    this.now,
  });

  final Future<List<MarketplaceOpenScheduledOffer>> Function() loadOffers;
  final Future<MarketplaceOpenScheduledOfferClaim> Function(String id) claimOffer;
  final MarketplaceVehicle? vehicle;
  final ValueChanged<MarketplaceOpenScheduledOfferClaim> onAccepted;
  final bool Function() accessCurrent;
  final String? targetId;
  final DateTime Function()? now;

  @override
  State<MarketplaceOpenScheduledOffersScreen> createState() =>
      _MarketplaceOpenScheduledOffersScreenState();
}

class _MarketplaceOpenScheduledOffersScreenState
    extends State<MarketplaceOpenScheduledOffersScreen> {
  List<MarketplaceOpenScheduledOffer> _rows = const [];
  bool _loading = true;
  bool _failed = false;
  bool _claiming = false;
  bool _accessLost = false;
  String? _message;
  Timer? _expiryTimer;

  DateTime get _now => (widget.now?.call() ?? DateTime.now()).toUtc();
  List<MarketplaceOpenScheduledOffer> get _current =>
      marketplaceCurrentOpenScheduledOffers(
        _rows, now: _now, vehicle: widget.vehicle,
      );

  @override
  void initState() {
    super.initState();
    unawaited(_refresh(initial: true));
    _expiryTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      // Only local expiry; no background polling or notification permission.
      if (!widget.accessCurrent()) {
        setState(() {
          _rows = const [];
          _accessLost = true;
        });
      } else if (_rows.any((row) => !row.currentAt(_now))) {
        setState(() => _rows = _current);
      }
    });
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh({bool initial = false}) async {
    if ((!initial && _loading) || _claiming) return;
    if (!widget.accessCurrent()) {
      if (mounted) {
        setState(() {
          _rows = const [];
          _accessLost = true;
          _loading = false;
        });
      }
      return;
    }
    setState(() {
      _loading = true;
      _failed = false;
      _accessLost = false;
      // Never make a stale list actionable while revalidating.
      _rows = const [];
    });
    try {
      final rows = await widget.loadOffers();
      if (!mounted) return;
      if (!widget.accessCurrent()) {
        setState(() => _accessLost = true);
        return;
      }
      setState(() {
        _rows = marketplaceCurrentOpenScheduledOffers(
          rows, now: _now, vehicle: widget.vehicle,
        );
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _rows = const [];
        _failed = true;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _claim(MarketplaceOpenScheduledOffer offer) async {
    if (_claiming || _loading || _failed || !widget.accessCurrent() ||
        !offer.currentAt(_now) ||
        !offer.compatibleWith(widget.vehicle) ||
        !_current.any((row) => row.id == offer.id)) {
      return;
    }
    setState(() => _claiming = true);
    var refresh = false;
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Aceptar reserva programada'),
          content: Text(
            'Reserva de ${offer.priceCup} CUP, recogida ${offer.pickupLocal} '
            '(hora de Cuba). Esta aceptación quedará registrada para '
            'un solo conductor. Comprueba tu agenda antes de confirmar.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Volver'),
            ),
            FilledButton(
              key: const ValueKey('open-scheduled-confirm'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Confirmar reserva'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      if (!widget.accessCurrent() || !offer.currentAt(_now) ||
          !offer.compatibleWith(widget.vehicle)) {
        refresh = true;
        throw StateError('OPEN_SCHEDULED_EXPIRED');
      }
      final claim = await widget.claimOffer(offer.id);
      if (!mounted || !widget.accessCurrent()) return;
      if (claim.offerId != offer.id ||
          !_openScheduledUuid(claim.assignmentId) ||
          !_openScheduledUuid(claim.jobId)) {
        throw StateError('OPEN_SCHEDULED_UNCONFIRMED');
      }
      setState(() => _rows = _rows.where((r) => r.id != offer.id).toList());
      // Only an affirmative server response may navigate to Programados.
      widget.onAccepted(claim);
    } catch (error) {
      if (!mounted) return;
      refresh = true;
      setState(() => _message = marketplaceOpenScheduledAcceptError(error));
    } finally {
      if (mounted) {
        setState(() => _claiming = false);
        if (refresh) unawaited(_refresh());
      }
    }
  }

  String _vehicleLabel(String code) => switch (code) {
    'motorcycle' => 'Moto',
    'bicitaxi' => 'Bicitaxi',
    'tricycle' => 'Triciclo',
    'light_car' => 'Auto',
    _ => code,
  };

  Widget _card(MarketplaceOpenScheduledOffer offer) {
    final isTarget = widget.targetId == offer.id;
    return Card(
      key: ValueKey('open-scheduled-offer-${offer.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isTarget)
              const Text('Reserva de tu aviso',
                style: TextStyle(fontWeight: FontWeight.w800)),
            const Text('Recogida programada', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('${offer.priceCup} CUP',
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Text('${offer.pickupLocal} · hora de Cuba',
              style: const TextStyle(fontWeight: FontWeight.w800)),
            Text('Aceptar antes de ${offer.deadlineLocal} · Cuba'),
            const Divider(height: 24),
            Text('Zona de recogida: ${offer.originArea}'),
            const SizedBox(height: 4),
            Text('Zona de destino: ${offer.destinationArea}'),
            const SizedBox(height: 10),
            Wrap(spacing: 12, runSpacing: 6, children: [
              Text(_vehicleLabel(offer.vehicleCode)),
              Text('${offer.passengerCount} ${offer.passengerCount == 1 ? "pasajero" : "pasajeros"}'),
              Text('${offer.stopCount} ${offer.stopCount == 1 ? "parada intermedia" : "paradas intermedias"}'),
              Text('${offer.distanceKm.toStringAsFixed(1)} km'),
              Text('${offer.durationMinutes} min previstos'),
            ]),
            const SizedBox(height: 12),
            const Text('Las direcciones exactas y los datos del cliente se muestran solo al conductor que confirme la reserva.'),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: ValueKey('open-scheduled-accept-${offer.id}'),
              onPressed: _claiming || _loading || _failed ||
                      !widget.accessCurrent() ||
                      !offer.compatibleWith(widget.vehicle)
                  ? null : () => unawaited(_claim(offer)),
              icon: const Icon(Icons.event_available_outlined),
              label: const Text('Aceptar reserva'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final access = widget.accessCurrent() && !_accessLost;
    final rows = access ? _current : const <MarketplaceOpenScheduledOffer>[];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reservas disponibles'),
        actions: [
          IconButton(
            tooltip: 'Actualizar reservas disponibles',
            onPressed: _loading || _claiming ? null : () => unawaited(_refresh()),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            const Text(
              'Servicios futuros para conductores compatibles. Solo la primera aceptación confirmada por el servidor obtiene la reserva.',
            ),
            const SizedBox(height: 12),
            if (_message != null) ...[
              Semantics(liveRegion: true, child: Text(_message!)),
              const SizedBox(height: 12),
            ],
            if (!access)
              const Text('Acceso no confirmado. Vuelve a Trabajos y actualiza.')
            else if (_loading)
              const Center(child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ))
            else if (_failed)
              const Text('No pudimos actualizar las reservas. Desliza o pulsa Actualizar.')
            else if (widget.vehicle == null)
              const Text('Selecciona un vehículo activo compatible en Trabajos.')
            else if (rows.isEmpty)
              const Text('No hay reservas compatibles disponibles en este momento.')
            else ...[
              if (widget.targetId != null &&
                  !rows.any((row) => row.id == widget.targetId))
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text('La reserva de tu aviso ya no está disponible.'),
                ),
              ...rows.map(_card),
            ],
          ],
        ),
      ),
    );
  }
}
