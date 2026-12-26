part of '../main.dart';

class _AssignedJobCard extends StatelessWidget {
  const _AssignedJobCard({
    required this.job,
    required this.scope,
    required this.busy,
    required this.showMap,
    this.cancellationDetail,
    this.scheduledCubaLabel,
    this.scheduledWaypoints,
    this.incompleteItinerary = false,
    this.agencyReservation = false,
    this.onPreview,
    this.onContact,
    this.onAdvance,
    this.manualFinishAction,
    this.onCancel,
    this.onRating,
  });

  final MarketplaceJob job;
  final String scope;
  final bool busy;
  final bool showMap;
  final MarketplaceJobCancellationDetail? cancellationDetail;
  final String? scheduledCubaLabel;
  final List<MarketplaceMapPoint>? scheduledWaypoints;
  final bool incompleteItinerary;
  final bool agencyReservation;
  final VoidCallback? onPreview;
  final VoidCallback? onContact;
  final VoidCallback? onAdvance;
  final Widget? manualFinishAction;
  final VoidCallback? onCancel;
  final VoidCallback? onRating;

  @override
  Widget build(BuildContext context) {
    if (scope == 'scheduled' && agencyReservation) {
      return MarketplaceConfirmedReservationCard(
        job: job,
        scheduledCubaLabel: scheduledCubaLabel,
        scheduledWaypoints: scheduledWaypoints,
        incompleteItinerary: incompleteItinerary,
        busy: busy,
        onPreview: onPreview,
        onContact: onContact,
        onCancel: onCancel,
      );
    }
    final origin =
        job.originText?.trim().isNotEmpty == true ? job.originText! : 'Origen';

    final destination = job.destinationText?.trim().isNotEmpty == true
        ? job.destinationText!
        : 'Destino';

    final cancelled = job.status == 'cancelled_by_driver' ||
        job.status == 'cancelled_by_customer';

    final completed = job.status == 'completed' || job.status == 'settled';

    final executing = job.status == 'accepted' ||
        job.status == 'en_route' ||
        job.status == 'pickup' ||
        job.status == 'in_progress';

    final statusColor = scope == 'scheduled'
        ? Colors.blue
        : cancelled
            ? kDanger
            : completed
                ? Colors.green
                : executing
                    ? Colors.orange
                    : _marketplaceJobStatusColor(context, job.status);

    final statusLabel = cancelled
        ? cancellationDetail?.cancelledBy == 'customer'
            ? 'Cancelado por el cliente'
            : cancellationDetail?.cancelledBy == 'driver'
                ? 'Cancelado por el conductor'
                : _marketplaceJobStatusLabel(job.status)
        : _marketplaceJobStatusLabel(job.status);

    final lastEvent = cancellationDetail?.cancelledAt ??
        job.completedAt ??
        job.cancelledAt ??
        job.acceptedAt ??
        job.updatedAt ??
        job.createdAt;

    final progressIndex = _marketplaceJobProgressIndex(job.status);

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  _marketplaceJobServiceLabel(job.serviceCode, isComfort: job.isComfort),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                _marketplaceMoneyLabel(job.finalPrice, job.currency),
                style: TextStyle(
                  color: appPrimaryColor(context),
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _RidePaymentLabel(
            key: ValueKey('work-assigned-payment-${job.id}'),
            method: job.ridePaymentMethod,
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: statusColor.withValues(alpha: .60),
                width: 1.2,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: .18),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _marketplaceJobStatusIcon(job.status),
                    color: statusColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        statusLabel,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _marketplaceJobStatusMessage(job.status),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (onAdvance != null) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: busy ? null : onAdvance,
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(_marketplaceJobStatusIcon(job.status)),
                label: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                    _marketplaceJobCanFinish(job)
                        ? 'Finalizar carrera'
                        : (_marketplaceJobActionLabel(job.nextAction) ??
                            'Continuar'),
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ),
            ),
          ],
          if (manualFinishAction != null) manualFinishAction!,
          if (onContact != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: busy ? null : onContact,
                icon: const Icon(Icons.contact_phone_rounded),
                label: const Text(
                  'Contactar cliente',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
          if (scope != 'history' && job.status != 'incident') ...[
            const SizedBox(height: 14),
            Row(
              children: List.generate(2, (index) {
                const labels = ['En camino', 'Finalizado'];

                final active = progressIndex >= index;

                return Expanded(
                  child: Column(
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: active
                              ? statusColor
                              : appMutedColor(context).withValues(alpha: .15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          active ? Icons.check_rounded : Icons.circle_outlined,
                          size: 14,
                          color: active ? Colors.white : appMutedColor(context),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        labels[index],
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight:
                              active ? FontWeight.w800 : FontWeight.w500,
                          color: active ? statusColor : appMutedColor(context),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.trip_origin_rounded, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(origin)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.location_on_outlined, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(destination)),
            ],
          ),
          if (showMap &&
              job.status != 'completed' &&
              job.originPoint != null &&
              job.destinationPoint != null) ...[
            const SizedBox(height: 14),
            SizedBox(height: 265, child: MarketplaceDriverMap(job: job)),
          ],
          if (job.scheduledFor != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.event_outlined, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Programado: ${scheduledCubaLabel ?? '${_marketplaceJobDateLabel(job.scheduledFor)} · hora local'}',
                  ),
                ),
              ],
            ),
          ],
          _CustomerServiceSpecifications(
            notes: job.customerNotes,
            passengers: job.passengerCount,
            weight: job.cargoWeightKg,
            volume: job.cargoVolumeM3,
            length: job.cargoLengthCm,
            width: job.cargoWidthCm,
            height: job.cargoHeightCm,
            bodyType: job.requiredBodyType,
            loadHelp: job.loadHelp,
            unloadHelp: job.unloadHelp,
            urgent: job.urgent,
            stopCount: job.stopCount,
          ),
          const SizedBox(height: 12),
          Text(
            _marketplaceJobBillingLabel(job),
            style: TextStyle(
              color: appMutedColor(context),
              fontWeight: FontWeight.w700,
            ),
          ),
          if (cancelled) ...[
            const SizedBox(height: 10),
            Text(
              cancellationDetail?.cancellationReason?.trim().isNotEmpty == true
                  ? 'Motivo: ${cancellationDetail!.cancellationReason}'
                  : 'Motivo no disponible',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            if (cancellationDetail?.cancelledAt != null) ...[
              const SizedBox(height: 4),
              Text(
                'Fecha: ${_marketplaceJobDateLabel(cancellationDetail!.cancelledAt)}',
                style: TextStyle(color: appMutedColor(context), fontSize: 12),
              ),
            ],
          ] else if (lastEvent != null) ...[
            const SizedBox(height: 6),
            Text(
              'Actualizado: ${_marketplaceJobDateLabel(lastEvent)}',
              style: TextStyle(color: appMutedColor(context), fontSize: 12),
            ),
          ],
          if (job.incidentReason?.trim().isNotEmpty == true) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 18,
                  color: kTertiary,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text('Incidencia: ${job.incidentReason}')),
              ],
            ),
          ],
          if (onCancel != null) ...[
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: busy ? null : onCancel,
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('Cancelar'),
                ),
              ],
            ),
          ],
          if (onRating != null) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: busy ? null : onRating,
              icon: const Icon(Icons.star_outline_rounded),
              label: const Text('Valorar cliente'),
            ),
          ],
        ],
      ),
    );
  }
}



/// The agency's confirmed reservation keeps the same visual language as its
/// pending card. Actions remain delegated to the assigned job screen.
class MarketplaceConfirmedReservationCard extends StatelessWidget {
  const MarketplaceConfirmedReservationCard({
    super.key,
    required this.job,
    required this.busy,
    this.scheduledCubaLabel,
    this.scheduledWaypoints,
    this.incompleteItinerary = false,
    this.onPreview,
    this.onContact,
    this.onCancel,
  });

  final MarketplaceJob job;
  final bool busy;
  final String? scheduledCubaLabel;
  final List<MarketplaceMapPoint>? scheduledWaypoints;
  final bool incompleteItinerary;
  final VoidCallback? onPreview, onContact, onCancel;

  @override
  Widget build(BuildContext context) {
    Widget stop(String label, String? address, Color color, IconData icon) =>
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 11, color: color,
                fontWeight: FontWeight.w700)),
              Text(address?.trim().isNotEmpty == true ? address! : 'Sin dirección',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            ],
          )),
        ]);

    return _BookingSurface(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Reserva de agencia', style: TextStyle(
                  color: _bookingGold, fontWeight: FontWeight.w800, fontSize: 12)),
                SizedBox(height: 3),
                Text('Confirmada', style: TextStyle(
                  color: _bookingMint, fontWeight: FontWeight.w900, fontSize: 18)),
              ],
            )),
            const SizedBox(width: 8),
            Flexible(child: Text(
              _marketplaceMoneyLabel(job.finalPrice, job.currency),
              textAlign: TextAlign.end,
              style: const TextStyle(color: _bookingMint, fontSize: 22,
                fontWeight: FontWeight.w900),
            )),
          ]),
          const SizedBox(height: 10),
          DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFF0C202A),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _bookingGold.withValues(alpha: .25)),
            ),
            child: Padding(padding: const EdgeInsets.all(10),
              child: Row(children: [
                const Icon(Icons.event_available_rounded, color: _bookingGold, size: 22),
                const SizedBox(width: 8),
                Expanded(child: Text(
                  scheduledCubaLabel ??
                    (job.scheduledFor == null ? 'Horario no disponible'
                      : '${_marketplaceJobDateLabel(job.scheduledFor)} · hora local'),
                  style: const TextStyle(color: _bookingGold, fontSize: 15,
                    fontWeight: FontWeight.w800),
                )),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          stop('Recogida', job.originText, _bookingMint, Icons.trip_origin_rounded),
          Padding(padding: const EdgeInsets.only(left: 8, top: 2, bottom: 2),
            child: Align(alignment: Alignment.centerLeft,
              child: Container(width: 2, height: 12, color: Colors.white30))),
          if (scheduledWaypoints != null)
            for (var i = 0; i < scheduledWaypoints!.length; i++) ...[
              stop('Parada ${i + 1}', scheduledWaypoints![i].label,
                _bookingGold, Icons.flag_outlined),
              const SizedBox(height: 8),
            ],
          if (incompleteItinerary)
            const Text('No se pudo verificar el detalle de las paradas. Actualiza la reserva.',
              style: TextStyle(color: _bookingGold)),
          stop('Destino', job.destinationText, _bookingCoral, Icons.location_on_outlined),
          const SizedBox(height: 8),
          if (onPreview != null)
            OutlinedButton.icon(
              key: ValueKey('confirmed-reservation-map-${job.id}'),
              onPressed: busy ? null : onPreview,
              icon: const Icon(Icons.route_rounded),
              label: const Text('Ver recorrido en el mapa'),
              style: OutlinedButton.styleFrom(foregroundColor: _bookingGold,
                minimumSize: const Size(0, 46),
                side: BorderSide(color: _bookingGold.withValues(alpha: .65))),
            ),
          if (onContact != null)
            FilledButton.icon(
              onPressed: busy ? null : onContact,
              icon: const Icon(Icons.contact_phone_rounded),
              label: const Text('Contactar cliente'),
              style: FilledButton.styleFrom(backgroundColor: _bookingMint,
                foregroundColor: const Color(0xFF092722),
                minimumSize: const Size(0, 46)),
            ),
          const SizedBox(height: 8),
          Text(_marketplaceJobServiceLabel(job.serviceCode, isComfort: job.isComfort),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          _RidePaymentLabel(
            key: ValueKey('work-assigned-payment-${job.id}'),
            method: job.ridePaymentMethod,
          ),
          _CustomerServiceSpecifications(
            compact: true,
            notes: job.customerNotes, passengers: job.passengerCount,
            weight: job.cargoWeightKg, volume: job.cargoVolumeM3,
            length: job.cargoLengthCm, width: job.cargoWidthCm,
            height: job.cargoHeightCm, bodyType: job.requiredBodyType,
            loadHelp: job.loadHelp, unloadHelp: job.unloadHelp,
            urgent: job.urgent, stopCount: job.stopCount,
          ),
          const Divider(height: 20, color: Colors.white12),
          Text(_marketplaceJobBillingLabel(job), style: const TextStyle(
            color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700)),
          if (job.updatedAt != null)
            Text('Actualizado: ${_marketplaceJobDateLabel(job.updatedAt)}',
              style: const TextStyle(color: Colors.white60, fontSize: 11)),
          if (onCancel != null)
            Align(alignment: Alignment.centerRight, child: TextButton.icon(
              onPressed: busy ? null : onCancel,
              icon: const Icon(Icons.cancel_outlined, size: 18),
              label: const Text('Cancelar'),
              style: TextButton.styleFrom(foregroundColor: _bookingCoral,
                minimumSize: const Size(0, 44)),
            )),
        ]),
      ),
    );
  }
}
