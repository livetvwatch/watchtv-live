import 'dart:convert';
import 'package:flutter/foundation.dart' show compute;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/channel.dart';
import 'channel_repository.dart';

List<Channel> _decodeCustomChannels(String raw) {
  final decoded = jsonDecode(raw) as List<dynamic>;
  return decoded
      .whereType<Map<String, dynamic>>()
      .map(Channel.fromJson)
      .toList();
}

String _encodeCustomChannels(List<Map<String, dynamic>> raw) => jsonEncode(raw);

class PrefsService {
  static const String _favoritesKey = 'watchtv_favorites';
  static const String _recentKey = 'watchtv_recent';
  static const String _banglaKey = 'watchtv_lang_bn';
  static const String _customChannelsKey = 'watchtv_custom_channels';
  static const String _autoFailoverKey = 'watchtv_auto_failover';
  static const String _useListViewKey = 'watchtv_use_list_view';
  static const String _defaultAspectKey = 'watchtv_default_aspect';

  Future<Set<String>> loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_favoritesKey) ?? []).toSet();
  }

  Future<void> saveFavorites(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_favoritesKey, ids.toList());
  }

  Future<List<String>> loadRecent() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_recentKey) ?? [];
  }

  Future<void> saveRecent(List<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_recentKey, ids.take(25).toList());
  }

  Future<bool> loadIsBangla() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_banglaKey) ?? false;
  }

  Future<void> saveIsBangla(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_banglaKey, value);
  }

  Future<bool> loadAutoFailover() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoFailoverKey) ?? true;
  }

  Future<void> saveAutoFailover(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoFailoverKey, value);
  }

  Future<bool> loadUseListView() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_useListViewKey) ?? false;
  }

  Future<void> saveUseListView(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_useListViewKey, value);
  }

  Future<String> loadDefaultAspect() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_defaultAspectKey) ?? 'fit';
  }

  Future<void> saveDefaultAspect(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_defaultAspectKey, value);
  }

  Future<List<Channel>> loadCustomChannels() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_customChannelsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      return await compute(_decodeCustomChannels, raw);
    } catch (_) {
      return [];
    }
  }

  Future<void> saveCustomChannels(List<Channel> channels) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = channels.map((c) => c.toJson()).toList();
    final encoded = await compute(_encodeCustomChannels, payload);
    await prefs.setString(_customChannelsKey, encoded);
  }

  Future<void> clearPlaylistCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(ChannelRepository.cacheKey);
    await prefs.remove(ChannelRepository.cacheTimeKey);
    await prefs.remove(ChannelRepository.cacheEtagKey);
  }
}
