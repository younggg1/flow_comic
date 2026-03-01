class SortUtils {
  static int compareNatural(String a, String b) {
    final aChars = a.codeUnits;
    final bChars = b.codeUnits;

    int i = 0;
    int j = 0;

    while (i < aChars.length && j < bChars.length) {
      if (_isDigit(aChars[i]) && _isDigit(bChars[j])) {
        String aNumStr = "";
        while (i < aChars.length && _isDigit(aChars[i])) {
          aNumStr += String.fromCharCode(aChars[i]);
          i++;
        }

        String bNumStr = "";
        while (j < bChars.length && _isDigit(bChars[j])) {
          bNumStr += String.fromCharCode(bChars[j]);
          j++;
        }

        final aNum = int.parse(aNumStr);
        final bNum = int.parse(bNumStr);

        if (aNum != bNum) return aNum.compareTo(bNum);
      } else {
        if (aChars[i] != bChars[j]) {
          return aChars[i].compareTo(bChars[j]);
        }
        i++;
        j++;
      }
    }

    return a.length.compareTo(b.length);
  }

  static bool _isDigit(int charCode) {
    return charCode >= 48 && charCode <= 57;
  }
}
