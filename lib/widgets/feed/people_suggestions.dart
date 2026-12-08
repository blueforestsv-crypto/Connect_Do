import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:connect_do/screens/main_content/contacts/contacts_screen.dart';
import 'package:connect_do/screens/people/user_profile_screen.dart';
import 'package:connect_do/services/contact_service.dart';
import 'package:connect_do/services/social_service.dart';
import 'package:connect_do/theme/brand.dart';
import 'package:connect_do/widgets/auth/auth_controls.dart';
import 'package:connect_do/widgets/feed/user_avatar.dart';

/// "Personas que quizá conozcas": carrusel dentro del inicio. Si no hay a
/// quién sugerir (o falla), no ocupa espacio.
class PeopleSuggestions extends StatefulWidget {
  const PeopleSuggestions({super.key});

  @override
  State<PeopleSuggestions> createState() => _PeopleSuggestionsState();
}

class _PeopleSuggestionsState extends State<PeopleSuggestions>
    with AutomaticKeepAliveClientMixin {
  static const _dismissedKey = 'sugerencias_descartadas';
  static const _maxDismissed = 200;

  List<PersonCard> _people = [];

  /// A quiénes ya se les envió (o se está enviando) la solicitud.
  final Set<String> _sent = {};

  // Al bajar por el inicio no se pierde lo que ya se tocó.
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final dismissed = (prefs.getStringList(_dismissedKey) ?? []).toSet();
      final people = await SocialService.suggestions();
      if (!mounted) return;
      setState(
        () => _people = people.where((p) => !dismissed.contains(p.id)).toList(),
      );
    } catch (_) {
      // Es un extra: sin conexión simplemente no aparece.
    }
  }

  Future<void> _connect(PersonCard person) async {
    if (!_sent.add(person.id)) return;
    setState(() {});
    try {
      await ContactService.sendContactRequest(receiverId: person.id);
    } catch (_) {
      if (!mounted) return;
      setState(() => _sent.remove(person.id));
      showAuthMessage(context, 'No se pudo enviar la solicitud.');
    }
  }

  Future<void> _dismiss(PersonCard person) async {
    setState(() => _people.remove(person));
    final prefs = await SharedPreferences.getInstance();
    final ids = [...?prefs.getStringList(_dismissedKey), person.id];
    await prefs.setStringList(
      _dismissedKey,
      ids.length > _maxDismissed
          ? ids.sublist(ids.length - _maxDismissed)
          : ids,
    );
  }

  Future<void> _openProfile(PersonCard person) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => UserProfileScreen(userId: person.id)),
    );
    // Pudo conectar, seguir o bloquear desde el perfil.
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_people.isEmpty) return const SizedBox.shrink();
    final palette = AuthPalette.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 8, 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Personas que quizá conozcas',
                    style: TextStyle(
                      fontFamily: Brand.displayFont,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: palette.title,
                    ),
                  ),
                ),
                TextButton(
                  onPressed:
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ContactsScreen(),
                        ),
                      ),
                  child: const Text(
                    'Ver más',
                    style: TextStyle(
                      fontFamily: Brand.displayFont,
                      fontWeight: FontWeight.w600,
                      color: Brand.blue,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            // Crece si la persona usa letra grande.
            height: 142 + MediaQuery.textScalerOf(context).scale(80),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: _people.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final person = _people[i];
                return _SuggestionCard(
                  key: ValueKey(person.id),
                  person: person,
                  sent: _sent.contains(person.id),
                  onTap: () => _openProfile(person),
                  onConnect: () => _connect(person),
                  onDismiss: () => _dismiss(person),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  final PersonCard person;
  final bool sent;
  final VoidCallback onTap;
  final VoidCallback onConnect;
  final VoidCallback onDismiss;

  const _SuggestionCard({
    super.key,
    required this.person,
    required this.sent,
    required this.onTap,
    required this.onConnect,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: palette.cardBorder),
    );
    const buttonText = TextStyle(
      fontFamily: Brand.displayFont,
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
    );

    return SizedBox(
      width: 164,
      child: Material(
        color: palette.card,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: UserAvatar(
                        name: person.name,
                        photo: person.photo,
                        radius: 34,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      person.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: Brand.displayFont,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: palette.title,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Expanded(
                      child: Text(
                        person.reason ?? person.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: Brand.displayFont,
                          fontSize: 12.5,
                          height: 1.25,
                          color: palette.muted,
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 38,
                      child:
                          sent
                              ? OutlinedButton(
                                onPressed: null,
                                style: OutlinedButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  shape: const StadiumBorder(),
                                ),
                                child: const FittedBox(
                                  child: Text('Enviada', style: buttonText),
                                ),
                              )
                              : FilledButton(
                                onPressed: onConnect,
                                style: FilledButton.styleFrom(
                                  backgroundColor: Brand.blue,
                                  foregroundColor: Colors.white,
                                  padding: EdgeInsets.zero,
                                  shape: const StadiumBorder(),
                                ),
                                child: const FittedBox(
                                  child: Text('Conectar', style: buttonText),
                                ),
                              ),
                    ),
                  ],
                ),
              ),
              Positioned(
                top: 0,
                right: 0,
                child: IconButton(
                  tooltip: 'Quitar a ${person.name}',
                  onPressed: onDismiss,
                  icon: Icon(
                    PhosphorIconsRegular.x,
                    size: 16,
                    color: palette.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
