import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/brand.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/widgets.dart';
import '../../data/models/user_model.dart';
import '../../roles/permissions.dart';
import '../../roles/role_registry.dart';
import '../../state/providers.dart';
import '../../state/session_controller.dart';
import 'service_widgets.dart';

/// A person looked up from whatever a record knows about them, with their picture. The key is made by [PersonRef.key] and
/// holds the user id, the email and the id of a property service tenant record, any of which may be empty. They are tried
/// in that order, because an id that belongs to another service, such as a tenant record, finds nobody in the profile
/// service and the next one is tried instead. Cached, so a list with the same person on many rows asks once. It is null
/// when nobody is found, and every widget that uses it then falls back to what the record itself says.
final personProvider = FutureProvider.family<UserModel?, String>((ref, key) async {
  final parts = key.split('|');
  final id = parts[0];
  var email = parts.length > 1 ? parts[1] : '';
  final tenantId = parts.length > 2 ? parts[2] : '';
  final profiles = ref.read(profileRepositoryProvider);
  Future<UserModel?> byId(String value) async {
    try {
      final u = await profiles.user(value);
      return u.id.isEmpty ? null : u;
    } catch (_) {
      return null;
    }
  }

  if (id.isNotEmpty) {
    final found = await byId(id);
    if (found != null) return found;
  }
  String? recordName;
  String? recordPhone;
  if (tenantId.isNotEmpty) {
    try {
      final t = await ref.read(propertyRepositoryProvider).tenant(tenantId);
      final linked = _text(t['userId']);
      recordName = _text(t['fullName']);
      recordPhone = _text(t['phoneNumber']);
      if (email.isEmpty) email = _text(t['email'])?.toLowerCase() ?? '';
      if (linked != null) {
        final found = await byId(linked);
        if (found != null) return found;
      }
    } catch (_) {
      // The tenant record is not readable by this person. The email may still find the account.
    }
  }
  if (email.isNotEmpty) {
    try {
      for (final u in await profiles.search(email)) {
        if (u.email.toLowerCase() == email) return u;
      }
    } catch (_) {
      // A person who cannot be looked up is shown by what the record says.
    }
  }
  if (recordName != null || email.isNotEmpty) {
    // Not a Premisave account, so there is no picture or profile to open, but the card still has a name and contacts.
    final names = (recordName ?? '').trim().split(RegExp(r'\s+'));
    return UserModel(
      id: '',
      firstName: names.isEmpty ? '' : names.first,
      lastName: names.length > 1 ? names.sublist(1).join(' ') : '',
      email: email,
      phoneNumber: recordPhone ?? '',
    );
  }
  return null;
});

/// Who is on the other side of a record. Any of the parts may be missing.
class PersonRef {
  const PersonRef({this.id, this.email, this.name, this.picture, this.tenantId});

  final String? id;

  /// The id of a tenant record in the property service. It is not a user id, and finds the person through the tenant.
  final String? tenantId;
  final String? email;
  final String? name;

  /// A picture the record already carries. The looked-up profile wins when there is one.
  final String? picture;

  bool get isKnown => (id ?? '').isNotEmpty || (email ?? '').isNotEmpty || (tenantId ?? '').isNotEmpty;

  String? get key {
    if (!isKnown) return null;
    return '${id ?? ''}|${(email ?? '').toLowerCase()}|${tenantId ?? ''}';
  }

  String get label {
    if ((name ?? '').isNotEmpty) return name!;
    if ((email ?? '').isNotEmpty) return email!;
    return 'Someone';
  }
}

/// Opens the profile of [person]. When only an email is known the account is looked up first. With [closePopup] the pop-up
/// the card sits in is closed before the profile opens, so the profile does not appear behind it.
Future<void> openPerson(BuildContext context, WidgetRef ref, PersonRef person, {bool closePopup = false}) async {
  final key = person.key;
  if (key == null) return;
  // Always looked up, because the id a record holds may belong to another service, such as a tenant record.
  final user = await ref.read(personProvider(key).future);
  final id = user?.id ?? '';
  if (!context.mounted) return;
  if (id.isEmpty) {
    showToast(context, 'This person has no profile to open.');
    return;
  }
  final router = GoRouter.of(context);
  if (closePopup) Navigator.of(context).pop();
  router.push('/people/$id');
}

/// A round profile picture that looks the person up. [size] is its width. Tapping it opens the person's profile. When
/// nothing is known about the person, [fallback] is shown if it is given.
class PersonAvatar extends ConsumerWidget {
  const PersonAvatar(this.person, {super.key, this.size = 42, this.tappable = true, this.fallback, this.preview = false});

  final PersonRef person;
  final double size;
  final bool tappable;
  final Widget? fallback;

  /// Opens a small profile pop-up instead of the whole profile, with a button for the whole profile.
  final bool preview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = person.key;
    final user = key == null ? null : ref.watch(personProvider(key)).valueOrNull;
    final hasName = (person.name ?? '').isNotEmpty || (person.email ?? '').isNotEmpty;
    if (user == null && !hasName && fallback != null) return fallback!;
    final name = user == null || user.fullName.trim().isEmpty ? person.label : user.fullName;
    final avatar = UserAvatar(initials: initialsOf(name), imageUrl: user?.profilePictureUrl ?? person.picture, size: size);
    if (!tappable || !person.isKnown) return avatar;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => preview ? showPersonPreview(context, ref, person) : openPerson(context, ref, person),
        child: avatar,
      ),
    );
  }
}

/// A person's full name, looked up from whatever the record knows. It shows the record's own wording while the account is
/// being found, and keeps it when nobody is found.
class PersonNameText extends ConsumerWidget {
  const PersonNameText(this.person, {super.key, this.style, this.maxLines = 1});

  final PersonRef person;
  final TextStyle? style;
  final int maxLines;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = person.key;
    final user = key == null ? null : ref.watch(personProvider(key)).valueOrNull;
    final full = user?.fullName.trim() ?? '';
    return Text(full.isNotEmpty ? full : person.label, maxLines: maxLines, overflow: TextOverflow.ellipsis, style: style);
  }
}

/// Email, username and phone of a person in one muted line, for under a name on a list row.
class PersonContactText extends ConsumerWidget {
  const PersonContactText(this.person, {super.key, this.style});

  final PersonRef person;
  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = person.key;
    final user = key == null ? null : ref.watch(personProvider(key)).valueOrNull;
    final email = (user?.email.isNotEmpty ?? false) ? user!.email : (person.email ?? '');
    final parts = <String>[
      if (user != null && user.username.isNotEmpty) '@${user.username}',
      if (email.isNotEmpty) email,
    ];
    if (parts.isEmpty) return const SizedBox.shrink();
    return Text(
      parts.join('  ·  '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style ?? TextStyle(fontSize: 12.5, color: context.mutedColor),
    );
  }
}

/// A small profile pop-up for a person: picture, name, how to reach them and the state of the account, with buttons for the
/// whole profile and, for administrators, the account page.
Future<void> showPersonPreview(BuildContext context, WidgetRef ref, PersonRef person) => showPersonPreviewFrom(context, person);

/// Same as [showPersonPreview], for code that has no reference at hand.
Future<void> showPersonPreviewFrom(BuildContext context, PersonRef person) async {
  if (!person.isKnown) return;
  await showFormSheet<void>(
    context,
    title: 'Profile',
    child: _PersonPreview(person),
  );
}

class _PersonPreview extends ConsumerWidget {
  const _PersonPreview(this.person);

  final PersonRef person;

  Widget _fact(BuildContext context, String label, String value, {bool copy = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.borderColor.op(0.55)))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(flex: 2, child: Text(label, style: TextStyle(fontSize: 12.5, color: context.mutedColor))),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Text(value, textAlign: TextAlign.right, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ),
          if (copy)
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: value));
                showToast(context, 'Copied');
              },
              child: Padding(padding: const EdgeInsets.only(left: 8), child: Icon(Icons.copy_rounded, size: 16, color: context.mutedColor)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = person.key!;
    final found = ref.watch(personProvider(key));
    if (found.isLoading) {
      return const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator()));
    }
    final user = found.valueOrNull;
    final name = (user?.fullName.trim().isNotEmpty ?? false) ? user!.fullName.trim() : person.label;
    final email = (user?.email.isNotEmpty ?? false) ? user!.email : (person.email ?? '');
    final id = user?.id ?? '';
    final address = <String>[if (user != null && user.address1.isNotEmpty) user.address1, if (user != null && user.address2.isNotEmpty) user.address2].join(', ');
    final me = ref.read(sessionProvider);
    final canManage = id.isNotEmpty && me.ownRole.can(Capability.manageUsers);

    void go(String path) {
      final router = GoRouter.of(context);
      Navigator.of(context).pop();
      router.push(path);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            UserAvatar(initials: initialsOf(name), imageUrl: user?.profilePictureUrl ?? person.picture, size: 64),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  if (user != null && user.username.isNotEmpty) Text('@${user.username}', style: TextStyle(fontSize: 13, color: context.mutedColor)),
                  if (user != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: <Widget>[
                          StatusPill(user.role.label, color: context.pal.accent, dense: true),
                          if (user.verified) const StatusPill('Verified', color: Brand.success, dense: true),
                          if (user.archived) const StatusPill('Archived', color: Brand.warning, dense: true) else if (!user.active) const StatusPill('Deactivated', color: Brand.danger, dense: true),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (email.isNotEmpty) _fact(context, 'Email', email, copy: true),
        if (user != null && user.phoneNumber.isNotEmpty) _fact(context, 'Phone', user.phoneNumber, copy: true),
        if (user != null && user.country.isNotEmpty) _fact(context, 'Country', user.country),
        if (address.isNotEmpty) _fact(context, 'Address', address),
        if (user != null) _fact(context, 'Identity', user.idVerified ? 'Verified' : 'Not verified'),
        if (id.isNotEmpty) _fact(context, 'Account ID', id.toUpperCase(), copy: true),
        if (id.isEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text('This person has no Premisave account to open.', style: TextStyle(fontSize: 13, color: context.mutedColor))),
        const SizedBox(height: 16),
        if (id.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              PButton(label: 'Open profile', icon: Icons.person_outline_rounded, small: true, onPressed: () => go('/people/$id')),
              if (canManage) PButton(label: 'Manage account', icon: Icons.manage_accounts_outlined, small: true, kind: PButtonKind.outline, onPressed: () => go('/admin/users/$id')),
            ],
          ),
      ],
    );
  }
}

/// A person's picture and name in one line, opening their profile when tapped. For text that names a person on a screen of
/// its own, where there is no list row to hold the picture.
class PersonLine extends ConsumerWidget {
  const PersonLine(this.person, {super.key, this.size = 30, this.detail, this.style});

  final PersonRef person;
  final double size;
  final String? detail;
  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = person.key;
    final user = key == null ? null : ref.watch(personProvider(key)).valueOrNull;
    final fullName = user?.fullName.trim() ?? '';
    final name = fullName.isNotEmpty ? fullName : person.label;
    return InkWell(
      onTap: person.isKnown ? () => openPerson(context, ref, person) : null,
      borderRadius: BorderRadius.circular(context.radius(10)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            UserAvatar(initials: initialsOf(name), imageUrl: user?.profilePictureUrl ?? person.picture, size: size),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: style ?? const TextStyle(fontWeight: FontWeight.w700)),
                  if (detail != null && detail!.isNotEmpty)
                    Text(detail!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: context.mutedColor)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A person's picture, name, username and email, for the top of a detail pop-up. [role] says what they were in the record,
/// for example "Sent by" or "Received by".
class PersonCard extends ConsumerWidget {
  const PersonCard(this.person, {super.key, this.role, this.inPopup = true, this.details = const <String>[], this.badges = const <Widget>[], this.preview = false});

  /// Opens a small profile pop-up when tapped, instead of going straight to the whole profile.
  final bool preview;

  final PersonRef person;
  final String? role;

  /// More lines under the name, for example what they did in the record.
  final List<String> details;

  /// Small tags under the lines, for example the team they belong to.
  final List<Widget> badges;

  /// True when the card sits in a pop-up, which is then closed before the profile opens.
  final bool inPopup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = person.key;
    final user = key == null ? null : ref.watch(personProvider(key)).valueOrNull;
    final fullName = user?.fullName.trim() ?? '';
    final name = fullName.isNotEmpty ? fullName : person.label;
    final email = (user?.email.isNotEmpty ?? false) ? user!.email : person.email;
    final lines = <String>[
      if (user != null && user.username.isNotEmpty) '@${user.username}',
      if (email != null && email.isNotEmpty) email,
    ];
    final card = Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.pal.accent.op(0.08),
        borderRadius: BorderRadius.circular(context.radius(14)),
      ),
      child: Row(
        children: <Widget>[
          UserAvatar(initials: initialsOf(name), imageUrl: user?.profilePictureUrl ?? person.picture, size: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (role != null)
                  Text(role!, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: context.mutedColor)),
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                for (final l in <String>[...lines, ...details])
                  Text(l, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: context.mutedColor)),
                if (badges.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Wrap(spacing: 6, runSpacing: 4, children: badges)),
              ],
            ),
          ),
          if (person.isKnown) Icon(Icons.chevron_right_rounded, color: context.mutedColor),
        ],
      ),
    );
    if (!person.isKnown) return card;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => preview ? showPersonPreview(context, ref, person) : openPerson(context, ref, person, closePopup: inPopup),
        child: card,
      ),
    );
  }
}

String? _text(Object? v) => v is String && v.isNotEmpty ? v : null;

/// The people in one wallet record, whichever shape it came in: a merged activity line (a counterparty), a transfer
/// (sender and recipient) or an admin record (the user). Each has the role to show above their card.
List<(String, PersonRef)> peopleOf(Map<String, dynamic> m) {
  final out = <(String, PersonRef)>[];
  final direction = _text(m['direction']);
  final counterEmail = _text(m['counterpartyEmail']);
  final counterId = _text(m['counterpartyId']);
  if (counterEmail != null || counterId != null || _text(m['counterpartyName']) != null) {
    out.add((direction == 'IN' ? 'Received from' : 'Sent to', PersonRef(id: counterId, email: counterEmail, name: _text(m['counterpartyName']))));
    return out;
  }
  final senderId = _text(m['senderId']) ?? _text(m['senderUserId']);
  final senderEmail = _text(m['senderEmail']);
  final recipientId = _text(m['recipientId']) ?? _text(m['recipientUserId']);
  final recipientEmail = _text(m['recipientEmail']);
  final sender = PersonRef(id: senderId, email: senderEmail, name: _text(m['senderName']));
  final recipient = PersonRef(id: recipientId, email: recipientEmail, name: _text(m['recipientName']));
  if (direction == 'SENT' && recipient.isKnown) {
    // The person's own history: only the other side is interesting.
    out.add(('Sent to', recipient));
  } else if (direction == 'RECEIVED' && sender.isKnown) {
    out.add(('Received from', sender));
  } else {
    if (sender.isKnown) out.add(('From', sender));
    if (recipient.isKnown) out.add(('To', recipient));
  }
  if (out.isEmpty) {
    final userId = _text(m['userId']);
    final email = _text(m['email']) ?? _text(m['accountNumber']);
    if (userId != null || email != null) out.add(('Account holder', PersonRef(id: userId, email: email, name: _text(m['userName']) ?? _text(m['fullName']))));
  }
  if (out.isEmpty) out.addAll(_namedPeople(m));
  return out;
}

/// The parts of a record that can name a person, with the role to show for each. A record names one as `tenantId`,
/// `tenantEmail`, `tenantName` and `tenantProfilePictureUrl`, or as a nested `tenant` object.
const Map<String, String> _personRoles = <String, String>{
  'tenant': 'Tenant',
  'applicant': 'Applicant',
  'owner': 'Owner',
  'homeOwner': 'Home owner',
  'landlord': 'Landlord',
  'guest': 'Guest',
  'booker': 'Booked by',
  'requester': 'Requested by',
  'buyer': 'Buyer',
  'seller': 'Seller',
  'agent': 'Agent',
  'manager': 'Manager',
  'caretaker': 'Caretaker',
  'reporter': 'Reported by',
  'assignee': 'Assigned to',
  'reviewer': 'Reviewer',
  'author': 'Author',
  'customer': 'Customer',
  'occupant': 'Occupant',
  'host': 'Host',
  'client': 'Client',
  'member': 'Member',
  'payer': 'Paid by',
  'user': 'User',
  'createdBy': 'Created by',
};

String? _firstText(Map<String, dynamic> m, List<String> keys) {
  for (final k in keys) {
    final v = _text(m[k]);
    if (v != null) return v;
  }
  return null;
}

List<(String, PersonRef)> _namedPeople(Map<String, dynamic> m) {
  final out = <(String, PersonRef)>[];
  final seen = <String>{};
  _personRoles.forEach((prefix, role) {
    PersonRef? person;
    final inner = m[prefix];
    if (inner is Map) {
      final j = Map<String, dynamic>.from(inner);
      final first = _text(j['firstName']);
      final last = _text(j['lastName']);
      // A tenant record has its own id and a `userId` that points at the account. A profile summary has only `id`, the
      // account itself. So a map with a `userId` key is a record, and its own id is not an account id.
      final isRecord = j.containsKey('userId');
      person = PersonRef(
        id: isRecord ? _text(j['userId']) : _text(j['id']),
        tenantId: isRecord && prefix == 'tenant' ? _text(j['id']) : null,
        email: _text(j['email']),
        name: _firstText(j, <String>['fullName', 'name', 'displayName']) ?? (first == null && last == null ? null : <String>[if (first != null) first, if (last != null) last].join(' ')),
        picture: _firstText(j, <String>['profilePictureUrl', 'profilePicture', 'picture', 'avatar']),
      );
    } else {
      // `tenantId` in the property service is the id of a tenant record, not of an account.
      final plain = _text(m['${prefix}Id']);
      person = PersonRef(
        id: _text(m['${prefix}UserId']) ?? (prefix == 'tenant' ? null : plain),
        tenantId: prefix == 'tenant' ? plain : null,
        email: _text(m['${prefix}Email']),
        name: _firstText(m, <String>['${prefix}Name', '${prefix}FullName']),
        picture: _firstText(m, <String>['${prefix}ProfilePictureUrl', '${prefix}ProfilePicture', '${prefix}Picture', '${prefix}Avatar']),
      );
    }
    final known = person.isKnown || (person.name ?? '').isNotEmpty;
    if (!known) return;
    // The same person under two names is shown once.
    final identity = person.key ?? 'name:${person.name}';
    if (seen.add(identity)) out.add((role, person));
  });
  if (out.isEmpty && m.containsKey('userId') && (_text(m['fullName']) != null || _text(m['email']) != null)) {
    // The record is a person: a tenant record, or an account summary with the account id under `userId`.
    out.add((
      m.containsKey('isBlacklisted') ? 'Tenant' : 'Person',
      PersonRef(
        id: _text(m['userId']),
        tenantId: m.containsKey('isBlacklisted') ? _text(m['id']) : null,
        email: _text(m['email']),
        name: _text(m['fullName']),
        picture: _text(m['profilePictureUrl']),
      ),
    ));
  }
  return out;
}

/// What a row shows in front: the picture of the main person when there is one, otherwise [icon] tinted by direction.
Widget walletRowLeading(BuildContext context, Map<String, dynamic> m, IconData icon) {
  final people = peopleOf(m);
  if (people.isNotEmpty) {
    // A transfer between two people shows the one who is not the viewer: the first when only one is known.
    final main = people.first.$2;
    return PersonAvatar(main, size: 42);
  }
  final direction = _text(m['direction']);
  final tint = direction == 'IN' ? Brand.success : (direction == 'OUT' ? Brand.danger : context.pal.accent);
  return Container(
    width: 42,
    height: 42,
    decoration: BoxDecoration(color: tint.op(0.12), borderRadius: BorderRadius.circular(context.radius(12))),
    child: Icon(icon, size: 21, color: tint),
  );
}

/// The cards for everyone in a record, to put above its details.
Widget walletRowHeader(BuildContext context, Map<String, dynamic> m) {
  final people = peopleOf(m);
  if (people.isEmpty) return const SizedBox.shrink();
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[for (final p in people) PersonCard(p.$2, role: p.$1, preview: true)],
  );
}
