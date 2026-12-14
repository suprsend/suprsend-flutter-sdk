import 'dart:async';

import 'package:flutter/material.dart';
import 'package:suprsend_flutter_sdk/suprsend_flutter_sdk.dart';

// Shows the user's notification preferences: categories with their channels and
// digest schedule, and the overall channel preferences.
class PreferencesScreen extends StatefulWidget {
  const PreferencesScreen({super.key});

  @override
  State<PreferencesScreen> createState() => _PreferencesScreenState();
}

class _PreferencesScreenState extends State<PreferencesScreen> {
  final SuprSendPreferences _preferences = SuprSend.user.preferences;
  final List<StreamSubscription<PreferenceResponse>> _subscriptions = [];

  PreferenceData? _data;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    // Updates are sent about 1 s after a toggle; the server's result arrives here.
    _subscriptions
      ..add(SuprSend.emitter.on(SSEmitterEvent.preferencesUpdated, (response) {
        if (response.body != null) setState(() => _data = response.body);
      }))
      ..add(SuprSend.emitter.on(SSEmitterEvent.preferencesError, (response) {
        _toast('Update failed: ${response.errorMessage}');
      }));
    _load();
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final response = await _preferences.getPreferences();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _data = response.isSuccess ? response.body : _data;
      _error = response.isSuccess
          ? null
          : '${response.errorType}: ${response.errorMessage}';
    });
  }

  // The optimistic updates return the changed data at once.
  void _apply(PreferenceResponse response) {
    if (!mounted) return;
    if (response.isSuccess) {
      setState(() => _data = response.body ?? _data);
    } else {
      _toast(response.errorMessage ?? 'Update failed');
    }
  }

  Future<void> _chooseDigest(
      PreferenceCategory category, CategoryDigestSchedule schedule) async {
    final response = await _preferences.updateDigestScheduleInCategory(
      category.category,
      UpdateCategoryDigestSchedulePayload(id: schedule.id),
    );
    _toast(response.isSuccess
        ? 'Digest set to ${schedule.label}'
        : 'Digest update failed: ${response.errorMessage}');
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: AppBar(
        title: const Text('Notification preferences'),
        backgroundColor: const Color(0xFFF2F2F7),
      ),
      body: SafeArea(child: _body()),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final data = _data;
    if (data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error ?? 'No preferences', textAlign: TextAlign.center),
        ),
      );
    }
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          for (final section
              in data.sections ?? const <PreferenceSection>[]) ...[
            if (section.name != null)
              _header(section.name!, section.description),
            for (final category
                in section.subcategories ?? const <PreferenceCategory>[])
              _categoryCard(category, theme),
          ],
          if (data.channelPreferences?.isNotEmpty ?? false) ...[
            _header('Overall channels',
                'Turn on to receive only required notifications on a channel.'),
            Card(
              child: Column(
                children: [
                  for (final channel in data.channelPreferences!)
                    SwitchListTile(
                      title: Text(channel.channel),
                      subtitle: Text(channel.isRestricted
                          ? 'Required only'
                          : 'All notifications'),
                      value: channel.isRestricted,
                      onChanged: (restricted) async => _apply(
                        await _preferences.updateOverallChannelPreference(
                          channel.channel,
                          restricted
                              ? ChannelLevelPreferenceOptions.required
                              : ChannelLevelPreferenceOptions.all,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _header(String title, String? description) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 0.5)),
          if (description != null)
            Text(description, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }

  Widget _categoryCard(PreferenceCategory category, ThemeData theme) {
    final schedules = category.digestScheduleOptions ?? const [];
    final active = schedules.where((s) => s.isUserSelected).firstOrNull ??
        schedules.where((s) => s.isDefault).firstOrNull;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            title: Text(category.name),
            subtitle: category.description == null
                ? null
                : Text(category.description!),
            value: category.preference == PreferenceOptions.optIn,
            onChanged: category.isEditable
                ? (on) async => _apply(
                      await _preferences.updateCategoryPreference(
                        category.category,
                        on ? PreferenceOptions.optIn : PreferenceOptions.optOut,
                      ),
                    )
                : null,
          ),
          if (category.channels?.isNotEmpty ?? false)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final channel in category.channels!)
                    FilterChip(
                      label: Text(channel.channel),
                      selected: channel.preference == PreferenceOptions.optIn,
                      onSelected: channel.isEditable
                          ? (on) async => _apply(
                                await _preferences
                                    .updateChannelPreferenceInCategory(
                                  channel.channel,
                                  on
                                      ? PreferenceOptions.optIn
                                      : PreferenceOptions.optOut,
                                  category.category,
                                ),
                              )
                          : null,
                    ),
                ],
              ),
            ),
          if (schedules.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  Text('Digest', style: theme.textTheme.bodyMedium),
                  const SizedBox(width: 12),
                  DropdownButton<CategoryDigestSchedule>(
                    value: active,
                    items: [
                      for (final schedule in schedules)
                        DropdownMenuItem(
                            value: schedule, child: Text(schedule.label)),
                    ],
                    onChanged: (schedule) {
                      if (schedule != null && schedule != active) {
                        _chooseDigest(category, schedule);
                      }
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
