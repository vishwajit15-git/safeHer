import 'dart:async';

import 'package:flutter/material.dart';
import 'package:safe_her_ai/models/trusted_contact.dart';
import 'package:safe_her_ai/services/contact_storage_service.dart';
import 'package:safe_her_ai/services/phone_contact_picker.dart';
import 'package:safe_her_ai/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Offline-first screen for managing up to 5 trusted emergency contacts.
class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  static const String _draftOpenKey = 'add_contact_draft_open';
  static const String _draftNameKey = 'add_contact_draft_name';
  static const String _draftPhoneKey = 'add_contact_draft_phone';
  static const String _draftRelKey = 'add_contact_draft_rel';

  final ContactStorageService _storage = ContactStorageService();
  List<TrustedContact> _contacts = const [];
  bool _isLoading = true;
  bool _sheetOpen = false;
  Timer? _draftDebounce;

  bool get _isAtLimit => _contacts.length >= ContactStorageService.maxContacts;

  @override
  void initState() {
    super.initState();
    _loadContactsAndRestoreDraft();
  }

  @override
  void dispose() {
    _draftDebounce?.cancel();
    super.dispose();
  }

  Future<void> _loadContactsAndRestoreDraft() async {
    final loaded = await _storage.loadContacts();
    final prefs = await SharedPreferences.getInstance();
    final hasDraft = prefs.getBool(_draftOpenKey) ?? false;

    if (!mounted) return;
    setState(() {
      _contacts = loaded;
      _isLoading = false;
    });

    if (hasDraft && !_isAtLimit) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_sheetOpen) {
          _openAddContactSheet(
            initialName: prefs.getString(_draftNameKey) ?? '',
            initialPhone: prefs.getString(_draftPhoneKey) ?? '',
            initialRelationship: prefs.getString(_draftRelKey) ?? '',
          );
        }
      });
    }
  }

  Future<void> _saveDraft({
    required bool isOpen,
    String name = '',
    String phone = '',
    String relationship = '',
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (!isOpen) {
      await prefs.remove(_draftOpenKey);
      await prefs.remove(_draftNameKey);
      await prefs.remove(_draftPhoneKey);
      await prefs.remove(_draftRelKey);
      return;
    }
    await prefs.setBool(_draftOpenKey, true);
    await prefs.setString(_draftNameKey, name);
    await prefs.setString(_draftPhoneKey, phone);
    await prefs.setString(_draftRelKey, relationship);
  }

  Future<void> _deleteContact(TrustedContact contact) async {
    final updated = await _storage.deleteContact(contact.id);
    if (!mounted) return;
    setState(() {
      _contacts = updated;
    });
  }

  Future<void> _openAddContactSheet({
    String initialName = '',
    String initialPhone = '',
    String initialRelationship = '',
  }) async {
    if (_isAtLimit || _sheetOpen) return;
    _sheetOpen = true;

    await _saveDraft(
      isOpen: true,
      name: initialName,
      phone: initialPhone,
      relationship: initialRelationship,
    );

    if (!mounted) {
      _sheetOpen = false;
      return;
    }

    final added = await showModalBottomSheet<TrustedContact>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: AppColors.surface,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTheme.radiusLg),
        ),
        side: BorderSide(color: AppColors.border, width: AppTheme.borderWidth),
      ),
      builder: (context) => _AddContactSheet(
        initialName: initialName,
        initialPhone: initialPhone,
        initialRelationship: initialRelationship,
        onDraftChanged: (name, phone, rel) {
          _draftDebounce?.cancel();
          _draftDebounce = Timer(const Duration(milliseconds: 400), () {
            _saveDraft(
              isOpen: true,
              name: name,
              phone: phone,
              relationship: rel,
            );
          });
        },
      ),
    );

    _sheetOpen = false;
    await _saveDraft(isOpen: false);

    if (added == null) return;

    final updated = await _storage.addContact(added);
    if (!mounted) return;
    setState(() {
      _contacts = updated;
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: const Text('Trusted Contacts'),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              )
            : Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: AppTheme.surfaceDecoration(),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_contacts.length} of ${ContactStorageService.maxContacts} contacts',
                                style: textTheme.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Saved locally for offline access',
                                style: textTheme.bodyMedium,
                              ),
                            ],
                          ),
                          if (_isAtLimit)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primaryMuted,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'Limit reached',
                                style: TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: _contacts.isEmpty
                          ? Container(
                              padding: const EdgeInsets.all(24),
                              decoration: AppTheme.surfaceDecoration(),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.contact_phone_outlined,
                                    size: 36,
                                    color: AppColors.textSecondary,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'No trusted contacts yet',
                                    style: textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Add up to 5 emergency contacts so they remain available without internet.',
                                    textAlign: TextAlign.center,
                                    style: textTheme.bodyMedium,
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              itemCount: _contacts.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final contact = _contacts[index];
                                return _ContactCard(
                                  contact: contact,
                                  onDelete: () => _deleteContact(contact),
                                );
                              },
                            ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _isAtLimit ? null : () => _openAddContactSheet(),
                      child: Text(
                        _isAtLimit
                            ? 'Maximum 5 Contacts Saved'
                            : 'Add Contact',
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  const _ContactCard({
    required this.contact,
    required this.onDelete,
  });

  final TrustedContact contact;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: AppTheme.surfaceDecoration(),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        contact.name,
                        style: textTheme.titleMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryMuted,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        contact.relationship,
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  contact.phoneNumber,
                  style: textTheme.bodyMedium,
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onDelete,
            tooltip: 'Delete contact',
            icon: const Icon(
              Icons.delete_outline,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _AddContactSheet extends StatefulWidget {
  const _AddContactSheet({
    required this.initialName,
    required this.initialPhone,
    required this.initialRelationship,
    required this.onDraftChanged,
  });

  final String initialName;
  final String initialPhone;
  final String initialRelationship;
  final void Function(String name, String phone, String relationship)
      onDraftChanged;

  @override
  State<_AddContactSheet> createState() => _AddContactSheetState();
}

class _AddContactSheetState extends State<_AddContactSheet> {
  final _formKey = GlobalKey<FormState>();
  final _contactPicker = PhoneContactPicker();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _relationshipController;

  bool _isPickingContact = false;
  String? _pickerError;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _phoneController = TextEditingController(
      text: PhoneNumberNormalizer.extractTenDigitIndianNumber(
        widget.initialPhone,
      ),
    );
    _relationshipController =
        TextEditingController(text: widget.initialRelationship);

    _nameController.addListener(_notifyDraft);
    _phoneController.addListener(_notifyDraft);
    _relationshipController.addListener(_notifyDraft);
  }

  @override
  void dispose() {
    _nameController.removeListener(_notifyDraft);
    _phoneController.removeListener(_notifyDraft);
    _relationshipController.removeListener(_notifyDraft);
    _nameController.dispose();
    _phoneController.dispose();
    _relationshipController.dispose();
    super.dispose();
  }

  void _notifyDraft() {
    widget.onDraftChanged(
      _nameController.text,
      _phoneController.text,
      _relationshipController.text,
    );
  }

  Future<void> _pickFromPhoneContacts() async {
    if (_isPickingContact) return;
    setState(() {
      _isPickingContact = true;
      _pickerError = null;
    });

    try {
      final picked = await _contactPicker.pickContact();
      if (!mounted) return;
      if (picked != null) {
        if (picked.name.isNotEmpty) {
          _nameController.text = picked.name;
        }
        if (picked.phoneDigits.isNotEmpty) {
          _phoneController.text = picked.phoneDigits;
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _pickerError = 'Could not open phone contacts. Enter details manually.';
      });
    } finally {
      if (mounted) {
        setState(() => _isPickingContact = false);
      }
    }
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final normalizedDigits =
        PhoneNumberNormalizer.extractTenDigitIndianNumber(_phoneController.text);

    final contact = TrustedContact(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: _nameController.text.trim(),
      phoneNumber: '+91 $normalizedDigits',
      relationship: _relationshipController.text.trim(),
    );

    Navigator.of(context).pop(contact);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: RepaintBoundary(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Add Trusted Contact', style: textTheme.titleLarge),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: 'Close',
                  icon: const Icon(Icons.close, color: AppColors.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _isPickingContact ? null : _pickFromPhoneContacts,
              icon: const Icon(Icons.contacts_outlined, size: 20),
              label: Text(
                _isPickingContact
                    ? 'Opening Phone Contacts...'
                    : 'Pick from Phone Contacts',
              ),
            ),
            if (_pickerError != null) ...[
              const SizedBox(height: 8),
              Text(
                _pickerError!,
                style: textTheme.bodyMedium?.copyWith(color: AppColors.error),
              ),
            ],
            const SizedBox(height: 14),
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Full Name',
                hintText: 'e.g. Ananya Sharma',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter a contact name';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              inputFormatters: [IndianPhoneInputFormatter()],
              decoration: const InputDecoration(
                labelText: 'Phone Number',
                prefixText: '+91 ',
                hintText: 'Paste or enter 10-digit number',
              ),
              validator: (value) {
                final digits = PhoneNumberNormalizer
                    .extractTenDigitIndianNumber(value ?? '');
                if (!RegExp(r'^\d{10}$').hasMatch(digits)) {
                  return 'Enter a valid 10-digit Indian phone number';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _relationshipController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Relationship',
                hintText: 'e.g. Mom, Brother, Roommate',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter a relationship label';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _submit,
              child: const Text('Save Contact'),
            ),
          ],
        ),
      ),
      ),
      ),
    );
  }
}
