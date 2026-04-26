import 'package:intl/intl.dart';

String formatEventDate(String? dateString) {
  if(dateString == null || dateString.isEmpty) return "Date TBA";

  try {
    DateTime parsedDate = DateTime.parse(dateString.trim());

    return DateFormat('dd MMM yyyy').format(parsedDate);
  } catch (e) {

    try {
      String datePart = dateString.split(' at ')[0];
      DateTime parsedDate = DateTime.parse(datePart);
      return DateFormat('dd MMM yyyy').format(parsedDate);
    } catch (_) {
      return dateString;
    }
  }
}

String formatEventTime(String? timeString) {
  if (timeString == null || timeString.isEmpty) return "TBA";

  try {
    DateTime tempDate = DateFormat("HH:mm:ss").parse(timeString);
    return DateFormat("h:mm a").format(tempDate);
  } catch (e) {
    return timeString;
  }
}

String cleanHtml(String? htmlString){
  if (htmlString == null) return "";

  String plainText = htmlString.replaceAll(RegExp(r'<[^>]*>|&nbsp;'), ' ');

  plainText = plainText
    .replaceAll('&#39;', "'")
    .replaceAll('&quot;', '"')
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>');

  return plainText.trim().replaceAll(RegExp(r' +'), ' ');
}