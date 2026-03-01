import 'dart:convert';

class Comic {
  final String id;
  final String title;
  final String
  path; // The root path of the comic (can contain multiple chapter folders)
  final String? coverPath;
  final DateTime dateAdded;
  DateTime lastReadDate;
  String? lastReadChapterId;
  int lastReadPageIndex;

  Comic({
    required this.id,
    required this.title,
    required this.path,
    this.coverPath,
    required this.dateAdded,
    required this.lastReadDate,
    this.lastReadChapterId,
    this.lastReadPageIndex = 0,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'path': path,
    'coverPath': coverPath,
    'dateAdded': dateAdded.toIso8601String(),
    'lastReadDate': lastReadDate.toIso8601String(),
    'lastReadChapterId': lastReadChapterId,
    'lastReadPageIndex': lastReadPageIndex,
  };

  factory Comic.fromJson(Map<String, dynamic> json) => Comic(
    id: json['id'],
    title: json['title'],
    path: json['path'],
    coverPath: json['coverPath'],
    dateAdded: DateTime.parse(json['dateAdded']),
    lastReadDate: DateTime.parse(json['lastReadDate']),
    lastReadChapterId: json['lastReadChapterId'],
    lastReadPageIndex: json['lastReadPageIndex'] ?? 0,
  );
}

class Chapter {
  final String id;
  final String title;
  final String path;
  final List<String> pagePaths;

  Chapter({
    required this.id,
    required this.title,
    required this.path,
    required this.pagePaths,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'path': path,
    'pagePaths': pagePaths,
  };

  factory Chapter.fromJson(Map<String, dynamic> json) => Chapter(
    id: json['id'],
    title: json['title'],
    path: json['path'],
    pagePaths: List<String>.from(json['pagePaths']),
  );
}
