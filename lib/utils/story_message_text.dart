/// Las reacciones y respuestas a historias se guardan escritas para quien
/// recibe ("Reaccionó ❤️ a tu historia"). Quien las envió debe leerlas
/// desde su lado ("Reaccionaste ❤️ a su historia"). Sirve también para los
/// mensajes viejos, porque se adapta al mostrarlo.
final _reaction = RegExp(r'^Reaccionó (.+) a tu historia$');
const _replyPrefix = '↩️ Respuesta a tu historia: ';

String storyMessageText(String text, {required bool isMe}) {
  if (!isMe) return text;
  final reaction = _reaction.firstMatch(text);
  if (reaction != null) {
    return 'Reaccionaste ${reaction.group(1)} a su historia';
  }
  if (text.startsWith(_replyPrefix)) {
    return '↩️ Respondiste a su historia: ${text.substring(_replyPrefix.length)}';
  }
  return text;
}
