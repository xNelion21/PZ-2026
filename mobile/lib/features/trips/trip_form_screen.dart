import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_client_provider.dart';
import '../../routing/app_routes.dart';
import 'trip_details.dart';
import 'trip_summary.dart';

class TripFormScreen extends ConsumerWidget {
  const TripFormScreen({super.key, this.id});
  final int? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tripId = id;
    if (tripId == null) return const _TripForm();
    final provider = tripDetailsProvider(tripId);
    final details = ref.watch(provider);
    return details.when(
      data: (trip) => _TripForm(key: ValueKey(tripId), trip: trip),
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (_, _) => Scaffold(
        appBar: AppBar(title: const Text('Edytuj podróż')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Nie udało się pobrać podróży.'),
              TextButton(
                onPressed: () => ref.invalidate(provider),
                child: const Text('Spróbuj ponownie'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TripForm extends ConsumerStatefulWidget {
  const _TripForm({super.key, this.trip});
  final TripDetails? trip;

  @override
  ConsumerState<_TripForm> createState() => _TripFormState();
}

class _TripFormState extends ConsumerState<_TripForm> {
  late final _original = widget.trip;
  late String _title = _original?.summary.title ?? '';
  late String _description = _original?.description ?? '';
  late DateTime? _start = _original?.summary.start;
  late DateTime? _end = _original?.summary.end;
  late final _wasRange =
      _original?.summary.end != null &&
      _original?.summary.end != _original?.summary.start;
  late bool _range = _wasRange;
  bool _saving = false;
  bool _submitted = false;
  String? _error;

  bool get _dirty =>
      _title != (_original?.summary.title ?? '') ||
      _description != (_original?.description ?? '') ||
      _start != _original?.summary.start ||
      _range != _wasRange ||
      (_range && _end != _original?.summary.end);

  String? get _dateError {
    if (_start == null) return 'Wybierz datę podróży.';
    if (!_range) return null;
    if (_end == null) return 'Wybierz datę zakończenia.';
    if (_end!.isBefore(_start!)) {
      return 'Koniec nie może być przed początkiem podróży.';
    }
    return null;
  }

  Future<void> _pickDate({required bool end}) async {
    FocusScope.of(context).unfocus();
    final first = end && _start != null ? _start! : DateTime(1);
    final current = (end ? _end ?? _start : _start) ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: current.isBefore(first) ? first : current,
      firstDate: first,
      lastDate: DateTime(9999, 12, 31),
      helpText: end
          ? 'Koniec podróży'
          : _range
          ? 'Początek podróży'
          : 'Data podróży',
    );
    if (!mounted || date == null) return;
    setState(() {
      if (end) {
        _end = date;
      } else {
        _start = date;
      }
    });
  }

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Odrzucić zmiany?'),
        content: const Text('Niezapisane zmiany w podróży zostaną utracone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Wróć do formularza'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Odrzuć'),
          ),
        ],
      ),
    );
    if (mounted && discard == true) context.pop();
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    final title = _title.trim();
    final description = _description.trim();
    final trip = _original;
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (title.isEmpty || _dateError != null) return;
    if (trip != null && trip.stops.any((stop) => stop.position == null)) {
      setState(
        () => _error =
            'Brakuje współrzędnych trasy. Odśwież podróż przed edycją.',
      );
      return;
    }
    final start = _start!;
    final end = _range ? _end! : start;
    final data = {
      'title': title,
      'description': description.isEmpty ? null : description,
      'startDate': start.toIso8601String().split('T').first,
      'endDate': end.toIso8601String().split('T').first,
      // PUT replaces the entire route, including points and segments.
      'points': [
        if (trip != null)
          for (final stop in trip.stops)
            {
              'orderIndex': stop.order,
              'name': stop.name,
              'latitude': stop.position!.latitude,
              'longitude': stop.position!.longitude,
            },
      ],
      'segments': [
        if (trip != null)
          for (final leg in trip.legs)
            {
              'fromPointOrderIndex': leg.from,
              'toPointOrderIndex': leg.to,
              'transportType': leg.transport,
            },
      ],
    };
    setState(() => _saving = true);
    int? createdId;
    try {
      final client = ref.read(apiClientProvider);
      if (trip == null) {
        final response = await client.post<Map<String, dynamic>>(
          '/api/trips',
          data: data,
        );
        createdId = response.data?['id'] as int?;
      } else {
        await client.put<void>('/api/trips/${trip.summary.id}', data: data);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Nie udało się zapisać podróży. Spróbuj ponownie.';
        });
      }
      return;
    }
    if (!mounted) return;
    ref.invalidate(tripsProvider);
    if (createdId != null) {
      context.pushReplacement('${AppRoutes.dashboard}/trips/$createdId');
      return;
    }
    if (trip != null) ref.invalidate(tripDetailsProvider(trip.summary.id));
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateError = _dateError;
    return PopScope(
      canPop: !_saving && !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_original == null ? 'Dodaj podróż' : 'Edytuj podróż'),
          leading: BackButton(onPressed: () => Navigator.maybePop(context)),
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 488),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Nazwa podróży', style: theme.textTheme.labelMedium),
                    const SizedBox(height: 8),
                    TextFormField(
                      initialValue: _title,
                      enabled: !_saving,
                      textCapitalization: TextCapitalization.sentences,
                      style: theme.textTheme.bodyLarge,
                      decoration: InputDecoration(
                        hintText: 'Np. Weekend w Gdańsku',
                        errorText: _submitted && _title.trim().isEmpty
                            ? 'Podaj nazwę podróży.'
                            : null,
                      ),
                      onChanged: (value) => setState(() => _title = value),
                    ),
                    const SizedBox(height: 24),
                    Text('Termin', style: theme.textTheme.labelMedium),
                    const SizedBox(height: 8),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('Jeden dzień')),
                        ButtonSegment(value: true, label: Text('Zakres dat')),
                      ],
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        selectedBackgroundColor: theme.colorScheme.primary,
                        selectedForegroundColor: theme.colorScheme.onPrimary,
                        side: BorderSide(color: theme.colorScheme.outline),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        textStyle: theme.textTheme.labelMedium,
                      ),
                      selected: {_range},
                      onSelectionChanged: _saving
                          ? null
                          : (values) => setState(() => _range = values.single),
                    ),
                    const SizedBox(height: 12),
                    _dateField(
                      _range ? 'Początek' : 'Data podróży',
                      _start,
                      end: false,
                    ),
                    if (_range) ...[
                      const SizedBox(height: 10),
                      _dateField('Koniec', _end, end: true),
                    ],
                    if (dateError != null &&
                        (_submitted || (_start != null && _end != null)))
                      _message(dateError),
                    const SizedBox(height: 24),
                    Text(
                      'Opis (opcjonalnie)',
                      style: theme.textTheme.labelMedium,
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      initialValue: _description,
                      enabled: !_saving,
                      textCapitalization: TextCapitalization.sentences,
                      minLines: 4,
                      maxLines: 8,
                      style: theme.textTheme.bodyLarge,
                      decoration: const InputDecoration(
                        hintText: 'Co chcesz zapamiętać z tej podróży?',
                      ),
                      onChanged: (value) =>
                          setState(() => _description = value),
                    ),
                    if (_error != null) _message(_error!),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(
                        _saving
                            ? 'Zapisywanie…'
                            : _original == null
                            ? 'Zapisz podróż'
                            : 'Zapisz zmiany',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _message(String message) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Semantics(
      liveRegion: true,
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );

  Widget _dateField(String label, DateTime? value, {required bool end}) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: _saving ? null : () => _pickDate(end: end),
        child: InputDecorator(
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: Icon(
              Icons.calendar_today_outlined,
              size: 19,
              color: theme.colorScheme.primary,
            ),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(label, style: theme.textTheme.bodyMedium),
              Text(
                value == null ? 'Wybierz datę' : formatTripDate(value),
                style: theme.textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
