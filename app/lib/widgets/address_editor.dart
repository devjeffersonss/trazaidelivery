import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../models/delivery_address.dart';
import '../services/app_services.dart';
import '../services/location_service.dart';
import '../services/region_service.dart';
import '../theme/app_motion.dart';
import 'trazai_map_layer.dart';

class AddressEditor extends StatefulWidget {
  const AddressEditor({
    super.key,
    this.initial,
    required this.region,
    required this.lockRegion,
    this.accuracy,
  });
  final DeliveryAddress? initial;
  final AppRegion region;
  final bool lockRegion;
  final double? accuracy;

  @override
  State<AddressEditor> createState() => _AddressEditorState();
}

class _AddressEditorState extends State<AddressEditor> {
  final _form = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final _mapCtrl = MapController();
  bool _draggingMap = false;
  bool _approximate = false;
  bool _pinSelected = false;
  bool get _needsPin => _approximate && !_pinSelected;
  late AppRegion _region = widget.initial?.region ?? widget.region;
  late final _street = TextEditingController(text: widget.initial?.street);
  late final _number = TextEditingController(text: widget.initial?.number);
  late final _district = TextEditingController(text: widget.initial?.district);
  late final _city = TextEditingController(text: widget.initial?.city);
  late final _state = TextEditingController(text: widget.initial?.state);
  late final _postal = TextEditingController(text: widget.initial?.postalCode);
  late final _extra = TextEditingController(text: widget.initial?.extra);
  late final _instructions = TextEditingController(
    text: widget.initial?.deliveryInstructions,
  );
  late String _nickname = widget.initial?.nickname ?? '';
  late LatLng? _origin = widget.initial?.point;
  late LatLng? _pin = _origin;
  bool _busy = false;
  bool _lookingUpPostal = false;
  String _lastAutoPostal = '';
  String? _postalSource;
  bool _offline = false;
  String? _error;
  String? _match;

  bool get _pt => _region == AppRegion.pt;
  String get _postalLabel => _pt ? 'Código postal' : 'CEP';
  String get _postalHint => _pt ? '0000-000' : '00000-000';

  @override
  void dispose() {
    for (final c in [
      _street,
      _number,
      _district,
      _city,
      _state,
      _postal,
      _extra,
      _instructions,
      _scroll,
    ]) {
      c.dispose();
    }
    _mapCtrl.dispose();
    super.dispose();
  }

  void _invalidate() {
    _origin = _pin = null;
    _approximate = false;
    _pinSelected = false;
    _match = _error = null;
    _offline = false;
  }

  Future<void> _lookupPostal(
    String rawText, {
    required bool overwriteExisting,
  }) async {
    final formatted = DeliveryAddress.formatPostalCode(rawText, _region);
    if (formatted == null) return;
    if (!overwriteExisting && _lastAutoPostal == '${_region.code}:$formatted') {
      return;
    }
    _lastAutoPostal = '${_region.code}:$formatted';
    setState(() {
      _lookingUpPostal = true;
      _postalSource = null;
    });
    try {
      final info = await AppServices.postal.lookup(formatted, _region);
      if (!mounted || info == null || info.region != _region) return;
      // Confere se o campo ainda corresponde ao mesmo código postal consultado
      if (DeliveryAddress.formatPostalCode(_postal.text, _region) !=
          formatted) {
        return;
      }
      var changed = false;
      if (info.street.isNotEmpty &&
          (overwriteExisting || _street.text.trim().isEmpty)) {
        _street.text = info.street;
        changed = true;
      }
      if (info.city.isNotEmpty &&
          (overwriteExisting || _city.text.trim().isEmpty)) {
        _city.text = info.city;
        changed = true;
      }
      if (info.district.isNotEmpty &&
          (overwriteExisting || _district.text.trim().isEmpty)) {
        _district.text = info.district;
        changed = true;
      }
      if (!_pt &&
          info.state.isNotEmpty &&
          (overwriteExisting || _state.text.trim().isEmpty)) {
        _state.text = info.state;
        changed = true;
      }
      if (changed) {
        setState(() {
          _invalidate();
          _postalSource = info.provider;
        });
        _form.currentState?.validate();
      }
    } finally {
      if (mounted) {
        setState(() => _lookingUpPostal = false);
      }
    }
  }

  DeliveryAddress get _address => DeliveryAddress(
    region: _region,
    street: _street.text.trim(),
    number: _number.text.trim(),
    city: _city.text.trim(),
    district: _district.text.trim(),
    state: _pt ? '' : _state.text.trim(),
    postalCode: DeliveryAddress.formatPostalCode(_postal.text, _region) ?? '',
    extra: _extra.text.trim(),
    nickname: _nickname.trim(),
    deliveryInstructions: _instructions.text.trim(),
    point: _pin,
  );

  void _move(LatLng point, {bool recenter = false}) {
    if (_busy) return;
    final meters = const Distance().as(LengthUnit.Meter, _origin!, point);
    if (_approximate && meters > 3000) {
      setState(() => _error = AppServices.i18n.t('address_outside_area'));
      return;
    }
    if (!_approximate && meters > 200) {
      setState(
        () => _error = 'Para mover mais de 200 m, altere a rua ou o número e faça uma nova busca.',
      );
      return;
    }
    setState(() {
      _pin = point;
      _pinSelected = !recenter;
      _error = null;
    });
  }

  Future<void> _submit({bool withoutMap = false}) async {
    if (_busy || _needsPin || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final address = _address;
    if (address.label.length > 250) {
      setState(() => _error = 'Encurte o endereço para até 250 caracteres.');
      return;
    }
    if (withoutMap && address.postalCode.isEmpty) {
      setState(
        () => _error = 'Informe o $_postalLabel para continuar sem o mapa.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _offline = false;
    });
    try {
      if (_pin == null && !withoutMap) {
        final found = await AppServices.location.resolveAddress(address);
        if (!mounted) return;
        setState(() {
          _pin = _origin = found.point;
          _approximate = found.approximate;
          _match = found.approximate ? null : found.details.label;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) _scroll.jumpTo(0);
        });
        return;
      }
      if (_pin != null && (_pin != _origin || _approximate)) {
        final adjusted = await AppServices.location.reverse(_pin!);
        if (adjusted.details.region != _region) {
          throw LocationFailure('Escolha um ponto em ${_region.countryName}.');
        }
        final postal = adjusted.details.postalCode;
        if (_approximate && postal.isNotEmpty &&
            !GeolocatorLocationService.matchesPostal(address.postalCode, postal, _region)) {
          throw LocationFailure(AppServices.i18n.t('address_outside_area'));
        }
      }
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, address);
      }
    } on LocationFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _offline = e.unavailable && _pin == null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Não foi possível localizar o endereço. Tente novamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? hint,
    bool required = false,
  }) {
    final postal = controller == _postal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        key: ValueKey(label),
        controller: controller,
        readOnly: _busy,
        keyboardType: postal
            ? TextInputType.number
            : TextInputType.streetAddress,
        textInputAction: controller == _extra
            ? TextInputAction.done
            : TextInputAction.next,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          helperText: postal && _postalSource != null
              ? 'Preenchido via $_postalSource'
              : null,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          suffixIcon: postal
              ? (_lookingUpPostal
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : IconButton(
                      key: const Key('postal_lookup_button'),
                      tooltip: 'Buscar pelo $_postalLabel',
                      icon: const Icon(Icons.search_rounded, size: 19),
                      onPressed: _busy
                          ? null
                          : () => _lookupPostal(
                              _postal.text,
                              overwriteExisting: true,
                            ),
                    ))
              : null,
        ),
        validator: (value) {
          final text = value?.trim() ?? '';
          if (required && text.isEmpty) return 'Obrigatório';
          if (postal &&
              text.isNotEmpty &&
              DeliveryAddress.formatPostalCode(text, _region) == null) {
            return 'Use $_postalHint';
          }
          return null;
        },
        onChanged: (val) {
          if (controller != _extra && (_pin != null || _error != null)) {
            setState(_invalidate);
          }
          if (postal) {
            if (_postalSource != null) {
              setState(() => _postalSource = null);
            }
            final formatted = DeliveryAddress.formatPostalCode(val, _region);
            if (formatted != null) {
              _lookupPostal(formatted, overwriteExisting: false);
            }
          }
        },
      ),
    );
  }

  Widget _map(LatLng pin) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: 225,
          child: Stack(
            children: [
              FlutterMap(
                mapController: _mapCtrl,
                options: MapOptions(
                  initialCenter: pin,
                  initialZoom: _approximate ? 15 : 17,
                  minZoom: 12,
                  maxZoom: 19,
                  onTap: (_, point) {
                    _move(point);
                    if (_error == null) {
                      _mapCtrl.move(point, _mapCtrl.camera.zoom);
                    }
                  },
                  onMapEvent: (event) {
                    final isDrag =
                        event.source == MapEventSource.dragStart ||
                        event.source == MapEventSource.onDrag ||
                        event.source == MapEventSource.dragEnd;
                    if (!isDrag) return;
                    if (event is MapEventMoveEnd) {
                      if (!_draggingMap) return;
                      setState(() => _draggingMap = false);
                      _move(event.camera.center);
                      if (_error != null && _pin != null) {
                        _mapCtrl.move(_pin!, event.camera.zoom);
                      }
                    } else if (!_draggingMap) {
                      setState(() => _draggingMap = true);
                    }
                  },
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                ),
                children: [
                  TrazAiMapLayer(
                    overlays: [
                      if (_origin != null && !_approximate)
                        CircleLayer(
                          circles: [
                            CircleMarker(
                              point: _origin!,
                              radius: 200,
                              useRadiusInMeter: true,
                              color: AppPalette.crimson.withValues(alpha: 0.08),
                              borderColor: AppPalette.crimson.withValues(
                                alpha: 0.32,
                              ),
                              borderStrokeWidth: 1.5,
                            ),
                          ],
                        ),
                      if (!_draggingMap && !_needsPin)
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: pin,
                              alignment: Alignment.topCenter,
                              width: 46,
                              height: 46,
                              child: const Icon(
                                Icons.location_on_rounded,
                                color: AppPalette.crimson,
                                size: 44,
                                shadows: [
                                  Shadow(color: Colors.black38, blurRadius: 8),
                                ],
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
              if (_draggingMap)
                IgnorePointer(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Transform.translate(
                          offset: const Offset(0, -26),
                          child: const Icon(
                            Icons.location_on_rounded,
                            color: AppPalette.crimson,
                            size: 46,
                            shadows: [
                              Shadow(color: Colors.black45, blurRadius: 10),
                            ],
                          ),
                        ),
                        Container(
                          width: 10,
                          height: 5,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Positioned(
                right: 8,
                top: 8,
                child: TrazAiMapControlBar(
                  recenterTooltip: 'Voltar ao ponto localizado',
                  recenterHighlighted: _origin != null && _pin != _origin,
                  onRecenter: _origin == null
                      ? null
                      : () {
                          _move(_origin!, recenter: true);
                          _mapCtrl.move(_origin!, _approximate ? 15 : 17);
                        },
                  onZoomIn: () => _mapCtrl.move(
                    _mapCtrl.camera.center,
                    (_mapCtrl.camera.zoom + 1).clamp(12, 19),
                  ),
                  onZoomOut: () => _mapCtrl.move(
                    _mapCtrl.camera.center,
                    (_mapCtrl.camera.zoom - 1).clamp(12, 19),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
      if (_match != null)
        Text(
          'Encontrado no mapa • $_match',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: AppPalette.inkOf(context),
          ),
        ),
      if (widget.accuracy != null && _origin == widget.initial?.point)
        Text(
          'Precisão do GPS de cerca de ${widget.accuracy!.round()} m',
          style: TextStyle(
            color: widget.accuracy! > 50
                ? AppPalette.crimsonTextOf(context)
                : AppPalette.mutedOf(context),
          ),
        ),
      Text(
        _approximate
            ? AppServices.i18n.t('address_approximate')
            : 'Arraste ou toque no mapa para ajustar o pino (até 200 m).',
        style: TextStyle(fontSize: 13, color: AppPalette.mutedOf(context)),
      ),
      const SizedBox(height: 18),
    ],
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _pt ? 'Morada de entrega' : 'Endereço de entrega',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                    tooltip: 'Fechar',
                  ),
                ],
              ),
              const SizedBox(height: 4),
              SegmentedButton<AppRegion>(
                segments: [
                  for (final r in AppRegion.values)
                    ButtonSegment(value: r, label: Text(r.countryName)),
                ],
                selected: {_region},
                onSelectionChanged: _busy || widget.lockRegion
                    ? null
                    : (values) => setState(() {
                        _region = values.first;
                        _postal.clear();
                        _state.clear();
                        _lastAutoPostal = '';
                        _postalSource = null;
                        _invalidate();
                      }),
              ),
              const SizedBox(height: 18),
              if (_pin != null) _map(_pin!),
              _field(_street, 'Rua ou avenida', required: true),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: _field(
                      _number,
                      _pt ? 'Porta' : 'Número',
                      required: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: _field(_postal, _postalLabel, hint: _postalHint),
                  ),
                ],
              ),
              _field(_city, _pt ? 'Localidade' : 'Cidade', required: true),
              if (!_pt) _field(_state, 'Estado ou UF'),
              _field(
                _district,
                _pt ? 'Freguesia (opcional)' : 'Bairro (opcional)',
              ),
              _field(
                _extra,
                _pt ? 'Andar e fração (opcional)' : 'Complemento (opcional)',
              ),
              const SizedBox(height: 4),
              const Text(
                'Apelido do endereço',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final option in [
                    ('Casa', Icons.home_rounded, 'casa'),
                    ('Trabalho', Icons.work_rounded, 'trabalho'),
                    ('Outro', Icons.place_rounded, 'outro'),
                  ])
                    ChoiceChip(
                      key: Key('address_nickname_${option.$3}'),
                      avatar: Icon(option.$2, size: 16),
                      label: Text(option.$1),
                      selected: _nickname == option.$1,
                      onSelected: _busy
                          ? null
                          : (sel) => setState(
                              () => _nickname = sel ? option.$1 : '',
                            ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const Key('address_instructions_field'),
                controller: _instructions,
                readOnly: _busy,
                maxLines: 2,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: 'Instruções de entrega / portaria (opcional)',
                  hintText: AppServices.i18n.t('delivery_instructions_hint'),
                  prefixIcon: const Icon(Icons.doorbell_outlined),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (_region != widget.region)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Ao confirmar, verá as lojas de ${_region.countryName} e os preços em ${_region.currencySymbol}.',
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    _error!,
                    style: TextStyle(color: AppPalette.crimsonTextOf(context)),
                  ),
                ),
              FilledButton(
                key: const Key('save_new_address_button'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                onPressed: _busy || _needsPin || _lookingUpPostal ? null : _submit,
                child: Text(
                  _busy
                      ? 'A verificar…'
                      : _pin == null
                      ? 'Localizar no mapa'
                      : _needsPin
                      ? AppServices.i18n.t('address_select_pin')
                      : 'Confirmar entrega aqui',
                ),
              ),
              if (_offline) ...[
                const SizedBox(height: 8),
                const Text(
                  'Sem o mapa, o país e a distância não serão verificados. A taxa de entrega será estimada.',
                ),
                TextButton(
                  onPressed: () => _submit(withoutMap: true),
                  child: const Text('Salvar sem localização'),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
