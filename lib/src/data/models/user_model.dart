import '../../roles/role.dart';
import 'json_utils.dart';

class UserModel {
  const UserModel({
    required this.id,
    this.username = '',
    this.firstName = '',
    this.middleName = '',
    this.lastName = '',
    this.email = '',
    this.phoneNumber = '',
    this.address1 = '',
    this.address2 = '',
    this.country = '',
    this.language = 'ENGLISH',
    this.profilePictureUrl,
    this.coverPhotoUrl,
    this.role = Role.client,
    this.verified = false,
    this.active = true,
    this.archived = false,
    this.usernameGenerated = false,
    this.idType = '',
    this.idNumber = '',
    this.idVerified = false,
    this.profileComplete = true,
    this.missingProfileItems = const <String>[],
  });

  final String id;
  final String username;
  final String firstName;
  final String middleName;
  final String lastName;
  final String email;
  final String phoneNumber;
  final String address1;
  final String address2;
  final String country;
  final String language;
  final String? profilePictureUrl;

  /// The wide picture at the top of the profile, if the person chose one.
  final String? coverPhotoUrl;
  final Role role;
  final bool verified;
  final bool active;
  final bool archived;
  final bool usernameGenerated;

  /// NATIONAL_ID, DRIVING_LICENCE, PASSPORT or RESIDENCE_PERMIT once a document has been verified, otherwise empty.
  final String idType;

  /// The document number. The account's owner gets it in full, everyone else gets nothing or a masked value.
  final String idNumber;

  /// Whether a photo of an identity document passed the instant check.
  final bool idVerified;

  /// A profile is complete only with a name, a phone number and a verified document. Other people's profiles do not say.
  final bool profileComplete;

  /// What is still missing, in words, for the owner's own profile.
  final List<String> missingProfileItems;

  factory UserModel.fromJson(Map<String, dynamic> j) {
    return UserModel(
      id: strOr(j['id'] ?? j['userId']),
      username: strOr(j['username']),
      firstName: strOr(j['firstName']),
      middleName: strOr(j['middleName']),
      lastName: strOr(j['lastName']),
      email: strOr(j['email']),
      phoneNumber: strOr(j['phoneNumber']),
      address1: strOr(j['address1']),
      address2: strOr(j['address2']),
      country: strOr(j['country']),
      language: strOr(j['language'], 'ENGLISH'),
      profilePictureUrl: str(j['profilePictureUrl']),
      coverPhotoUrl: str(j['coverPhotoUrl']),
      role: Role.parse(j['role']),
      verified: boolOr(j['verified']),
      active: boolOr(j['active'], true),
      archived: boolOr(j['archived']),
      usernameGenerated: boolOr(j['usernameGenerated']),
      idType: strOr(j['idType']),
      idNumber: strOr(j['idNumber']),
      idVerified: boolOr(j['idVerified']),
      // An older server does not send it. Then nothing is claimed to be missing.
      profileComplete: boolOr(j['profileComplete'], true),
      missingProfileItems: stringList(j['missingProfileItems']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'username': username,
        'firstName': firstName,
        'middleName': middleName,
        'lastName': lastName,
        'email': email,
        'phoneNumber': phoneNumber,
        'address1': address1,
        'address2': address2,
        'country': country,
        'language': language,
        'profilePictureUrl': profilePictureUrl,
        'coverPhotoUrl': coverPhotoUrl,
        'role': role.api,
        'verified': verified,
        'active': active,
        'archived': archived,
        'usernameGenerated': usernameGenerated,
        'idType': idType,
        'idNumber': idNumber,
        'idVerified': idVerified,
        'profileComplete': profileComplete,
        'missingProfileItems': missingProfileItems,
      };

  /// Best available name for display.
  String get displayName {
    final n = '$firstName $lastName'.trim();
    if (n.isNotEmpty) return n;
    if (username.isNotEmpty && !username.contains('@')) return username;
    if (email.isNotEmpty) return email.split('@').first;
    return 'Premisave member';
  }

  String get fullName {
    final parts = <String>[firstName, middleName, lastName].where((p) => p.trim().isNotEmpty);
    final n = parts.join(' ').trim();
    return n.isEmpty ? displayName : n;
  }

  String get initials {
    final f = firstName.trim();
    final l = lastName.trim();
    if (f.isNotEmpty && l.isNotEmpty) return (f[0] + l[0]).toUpperCase();
    final d = displayName.trim();
    if (d.isEmpty) return 'P';
    final bits = d.split(RegExp(r'\s+'));
    if (bits.length > 1) return (bits[0][0] + bits[1][0]).toUpperCase();
    return d[0].toUpperCase();
  }

  UserModel copyWith({String? profilePictureUrl, String? coverPhotoUrl}) => UserModel(
        id: id,
        username: username,
        firstName: firstName,
        middleName: middleName,
        lastName: lastName,
        email: email,
        phoneNumber: phoneNumber,
        address1: address1,
        address2: address2,
        country: country,
        language: language,
        profilePictureUrl: profilePictureUrl ?? this.profilePictureUrl,
        coverPhotoUrl: coverPhotoUrl ?? this.coverPhotoUrl,
        role: role,
        verified: verified,
        active: active,
        archived: archived,
        usernameGenerated: usernameGenerated,
        idType: idType,
        idNumber: idNumber,
        idVerified: idVerified,
        profileComplete: profileComplete,
        missingProfileItems: missingProfileItems,
      );

  /// "National ID", "Driving licence" and so on, for the verified document.
  String get idTypeLabel => idTypeLabelOf(idType);
}

String idTypeLabelOf(String api) {
  switch (api) {
    case 'NATIONAL_ID':
      return 'National ID';
    case 'DRIVING_LICENCE':
      return 'Driving licence';
    case 'PASSPORT':
      return 'Passport';
    case 'RESIDENCE_PERMIT':
      return 'Residence permit';
    default:
      return 'Identity document';
  }
}
