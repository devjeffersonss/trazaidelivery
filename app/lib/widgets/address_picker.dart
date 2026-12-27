import 'package:material_ui/material_ui.dart';

import '../models/delivery_address.dart';
import '../services/app_services.dart';
import '../services/location_service.dart';
import '../services/region_service.dart';
import '../theme/app_motion.dart';
import 'address_editor.dart';

typedef AddressSelection = ({
  DeliveryAddress? selected,
  List<DeliveryAddress> saved,
});

class AddressPicker extends StatefulWidget {
  const AddressPicker({
    super.key,
    required this.saved,
    required this.selected,
    required this.region,
    this.lockRegion = false,
  });

  final List<DeliveryAddress> saved;
  final DeliveryAddress? selected;
  final AppRegion region;
  final bool lockRegion;

  @override
  State<AddressPicker> createState() => _AddressPickerState();
}

class _AddressPickerState extends State<AddressPicker> {
  bool _busy = false;
  LocationFailure? _error;

  Future<void> _gps() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await AppServices.location.getCurrentAddress();
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (widget.lockRegion && result.details.region != widget.region) {
        throw LocationFailure(
          'A sacola contém itens de ${widget.region.countryName}. Escolha um endereço nesse país ou esvazie a sacola.',
        );
      }
      setState(() => _busy = false);
      await _edit(gps: result);
    } on LocationFailure catch (e) {
      if (mounted) setState(() => _error = e);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = const LocationFailure(
            'Não foi possível obter a localização. Digite o endereço ou tente novamente.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit({DeliveryAddress? original, LocationResult? gps}) async {
    final address = await showModalBottomSheet<DeliveryAddress>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppPalette.surfaceOf(context),
      builder: (_) => AddressEditor(
        initial: gps?.details ?? original,
        region: widget.region,
        lockRegion: widget.lockRegion,
        accuracy: gps?.accuracy,
      ),
    );
    if (!mounted || address == null) return;
    final saved = [
      address,
      ...widget.saved.where(
        (a) =>
            a != original &&
            a.label.toLowerCase() != address.label.toLowerCase(),
      ),
    ];
    if (saved.length > 15) {
      setState(
        () => _error = const LocationFailure(
          'Limite de 15 endereços. Remova um antes de adicionar outro.',
        ),
      );
      return;
    }
    Navigator.pop<AddressSelection>(context, (selected: address, saved: saved));
  }

  Future<void> _remove(DeliveryAddress address) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover endereço?'),
        content: Text(address.label),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (!mounted || remove != true) return;
    Navigator.pop<AddressSelection>(context, (
      selected: address == widget.selected ? null : widget.selected,
      saved: widget.saved.where((a) => a != address).toList(),
    ));
  }

  IconData _nicknameIcon(DeliveryAddress address, bool selected) {
    if (selected) return Icons.check_circle_rounded;
    final nick = address.nickname.toLowerCase();
    if (nick == 'casa' || nick == 'home') return Icons.home_rounded;
    if (nick == 'trabalho' || nick == 'work') return Icons.work_rounded;
    return Icons.location_on_outlined;
  }

  Widget _row(DeliveryAddress address) {
    final selected = address == widget.selected;
    final legacy = address.region == null;
    final locked =
        widget.lockRegion && !legacy && address.region != widget.region;
    return ListTile(
      enabled: !_busy,
      contentPadding: EdgeInsets.zero,
      minLeadingWidth: 22,
      leading: Icon(
        _nicknameIcon(address, selected),
        color: selected
            ? AppPalette.crimsonTextOf(context)
            : AppPalette.mutedOf(context),
      ),
      title: Row(
        children: [
          if (address.hasNickname) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              margin: const EdgeInsets.only(right: 6),
              decoration: BoxDecoration(
                color: selected
                    ? AppPalette.selectedChipOf(context)
                    : AppPalette.subtleSurfaceOf(context),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                address.nickname,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: selected
                      ? AppPalette.crimsonTextOf(context)
                      : AppPalette.inkOf(context),
                ),
              ),
            ),
          ],
          Expanded(
            child: Text(
              address.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            legacy
                ? 'Confirme os dados antes de usar'
                : [
                    if (address.extra.isNotEmpty) address.extra,
                    address.locality,
                  ].join(' • '),
          ),
          if (address.hasDeliveryInstructions)
            Text(
              'Portaria: ${address.deliveryInstructions}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
      onTap: () {
        if (locked) {
          setState(
            () => _error = LocationFailure(
              'A sacola contém itens de ${widget.region.countryName}. Escolha um endereço nesse país ou esvazie a sacola.',
            ),
          );
        } else if (legacy) {
          _edit(original: address);
        } else {
          Navigator.pop<AddressSelection>(context, (
            selected: address,
            saved: widget.saved,
          ));
        }
      },
      trailing: PopupMenuButton<String>(
        enabled: !_busy,
        tooltip: 'Opções do endereço',
        onSelected: (action) =>
            action == 'edit' ? _edit(original: address) : _remove(address),
        itemBuilder: (_) => [
          if (!locked)
            const PopupMenuItem(value: 'edit', child: Text('Editar')),
          const PopupMenuItem(value: 'remove', child: Text('Remover')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Onde quer receber?',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            Material(
              color: AppPalette.selectedChipOf(context),
              borderRadius: BorderRadius.circular(16),
              child: ListTile(
                key: const Key('use_current_location'),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                leading: _busy
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(
                        Icons.my_location_rounded,
                        color: AppPalette.crimson,
                      ),
                title: Text(
                  _busy ? 'A localizar…' : 'Usar minha localização atual',
                  style: TextStyle(
                    color: AppPalette.crimsonTextOf(context),
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                subtitle: const Text('Confira o ponto de entrega no mapa'),
                onTap: _busy ? null : _gps,
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: 12),
              Text(
                error.message,
                style: TextStyle(color: AppPalette.crimsonTextOf(context)),
              ),
              if (error.canOpenAppSettings || error.canOpenLocationSettings)
                TextButton(
                  onPressed: error.canOpenAppSettings
                      ? AppServices.location.openAppSettings
                      : AppServices.location.openLocationSettings,
                  child: const Text('Abrir configurações'),
                ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _edit(),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
              ),
              icon: const Icon(Icons.add_rounded),
              label: Text(
                widget.region == AppRegion.pt
                    ? 'Adicionar morada'
                    : 'Adicionar endereço',
              ),
            ),
            if (widget.saved.isNotEmpty) ...[
              const SizedBox(height: 20),
              const Text(
                'Endereços salvos',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              for (final a in widget.saved) _row(a),
            ],
          ],
        ),
      ),
    );
  }
}
