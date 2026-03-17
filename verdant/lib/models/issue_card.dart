class IssueCard {
  const IssueCard({
    required this.title,
    required this.description,
    required this.points,
  });

  final String title;
  final String description;
  final List<String> points;
}
