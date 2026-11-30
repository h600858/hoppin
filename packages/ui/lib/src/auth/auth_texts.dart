import 'package:domain/domain.dart';

// Every text the login shows, in one place, so tests and screens agree.

String failureText(AuthFailureCode code) => switch (code) {
  AuthFailureCode.invalidPhoneNumber =>
    'Det ser ikke ut som et gyldig mobilnummer.',
  AuthFailureCode.invalidCode => 'Koden stemmer ikke. Prøv igjen.',
  AuthFailureCode.tooManyAttempts =>
    'For mange forsøk. Vent litt og prøv igjen.',
  AuthFailureCode.network => 'Fikk ikke kontakt. Sjekk nettet og prøv igjen.',
  AuthFailureCode.unknown => 'Noe gikk galt. Prøv igjen.',
};

({String title, String body}) refusalText(LinkRefusal reason) =>
    switch (reason) {
      LinkRefusal.notRegistered => (
        title: 'Nummeret ditt er ikke registrert',
        body: 'Ta kontakt med skolen, så legger de deg inn.',
      ),
      LinkRefusal.noAccess => (
        title: 'Du har ikke tilgang lenger',
        body: 'Ta kontakt med skolen hvis dette er feil.',
      ),
      LinkRefusal.severalRoles => (
        title: 'Nummeret ditt er registrert flere steder',
        body: 'Skolen har fått beskjed og ordner det. Prøv igjen senere.',
      ),
    };

String roleText(Session session) {
  if (session.isSubstitute) return 'vikar';
  return session.isAdmin ? 'administrator' : 'ansatt';
}
