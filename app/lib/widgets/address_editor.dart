import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../models/delivery_address.dart';
import '../services/app_services.dart';
import '../services/location_service.dart';
import '../services/region_service.dart';
import '../theme/app_motion.dart';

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
    super.dispose();
  }

  void _invalidate() {
    _origin = _pin = null;
    _match = _error = null;
    _offline = false;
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

  void _move(LatLng point) {
    if (_busy) return;
    if (const Distance().as(LengthUnit.Meter, _origin!, point) > 200) {
      setState(
        () => _error = 'Para mover mais de 200 m, altere a rua ou o número e faça uma nova busca.',
      );
      return;
    }
    setState(() {
      _pin = point;
      _error = null;
    });
  }

  Future<void> _submit({bool withoutMap = false}) async {
    if (_busy || !_form.currentState!.validate()) return;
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
          _match = found.details.label;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) _scroll.jumpTo(0);
        });
        return;
      }
      if (_pin != null && _pin != _origin) {
        final adjusted = await AppServices.location.reverse(_pin!);
        if (adjusted.details.region != _region) {
          throw LocationFailure('Escolha um ponto em ${_region.countryName}.');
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
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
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
        onChanged: (_) {
          if (controller != _extra && (_pin != null || _error != null)) {
            setState(_invalidate);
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
          height: 175,
          child: FlutterMap(
            options: MapOptions(
              initialCenter: pin,
              initialZoom: 17,
              minZoom: 15,
              maxZoom: 19,
              onTap: (_, point) => _move(point),
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
                maxNativeZoom: 18,
                userAgentPackageName: 'br.com.trazai.delivery',
              ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: pin,
                    alignment: Alignment.topCenter,
                    width: 44,
                    height: 44,
                    child: const Icon(
                      Icons.location_on_rounded,
                      color: AppPalette.crimson,
                      size: 44,
                      shadows: [Shadow(color: Colors.white, blurRadius: 5)],
                    ),
                  ),
                ],
              ),
              const Align(
                alignment: Alignment.bottomRight,
                child: ColoredBox(
                  color: Colors.white,
                  child: Text(
                    ' Esri • World Street Map ',
                    style: TextStyle(fontSize: 10),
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
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      if (widget.accuracy != null && _origin == widget.initial?.point)
        Text(
          'Precisão do GPS de cerca de ${widget.accuracy!.round()} m',
          style: TextStyle(
            color: widget.accuracy! > 50
                ? AppPalette.crimsonDark
                : AppPalette.muted,
          ),
        ),
      const Text(
        'Toque no mapa para ajustar o ponto de entrega.',
        style: TextStyle(fontSize: 13, color: AppPalette.muted),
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
                    style: const TextStyle(color: AppPalette.crimsonDark),
                  ),
                ),
              FilledButton(
                key: const Key('save_new_address_button'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                onPressed: _busy ? null : _submit,
                child: Text(
                  _busy
                      ? 'A verificar…'
                      : _pin == null
                      ? 'Localizar no mapa'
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
