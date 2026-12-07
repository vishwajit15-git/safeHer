import 'dart:convert';

import 'package:safe_her_ai/models/trusted_contact.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local persistence service for trusted emergency contacts.
///
/// Stores up to [maxContacts] contacts in [SharedPreferences] so they remain
/// available offline without network access.
class ContactStorageService {
  static const String _storageKey = 'trusted_contacts_v1';
  static const int maxContacts = 5;

  Future<List<TrustedContact>> loadContacts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) {
      return const [];
    }

    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      return const [];
    }

    return decoded
        .whereType<Map<String, dynamic>>()
        .map(TrustedContact.fromJson)
        .take(maxContacts)
        .toList();
  }

  Future<List<TrustedContact>> addContact(TrustedContact contact) async {
    final contacts = List<TrustedContact>.from(await loadContacts());
    if (contacts.length >= maxContacts) {
      throw StateError('Maximum of $maxContacts trusted contacts reached.');
    }

    contacts.add(contact);
    await _persist(contacts);
    return contacts;
  }

  Future<List<TrustedContact>> deleteContact(String id) async {
    final contacts = List<TrustedContact>.from(await loadContacts());
    contacts.removeWhere((c) => c.id == id);
    await _persist(contacts);
    return contacts;
  }

  Future<void> _persist(List<TrustedContact> contacts) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(contacts.map((c) => c.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
  }
}
