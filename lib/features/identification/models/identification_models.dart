import '../../watchlist/models/watchlist_models.dart';

// Models for the Bird Identification wizard, matching iOS
// `IdentificationFlowTypes.swift` & `IdentificationModels.swift`.

enum FilterCategory {
  dateLocation('Location & Date', 'Select where and when you saw the bird'),
  size('Size', 'Estimate the bird\'s size'),
  shape('Shape', 'Choose the overall body shape'),
  fieldMarks('Field Marks', 'Pick distinctive markings & colors');

  final String title;
  final String subtitle;
  const FilterCategory(this.title, this.subtitle);
}

enum IdentificationStep { dateLocation, size, shape, fieldMarks, gui, result }

class FieldMarkModel {
  final String id;
  final String shapeId;
  final String area;

  const FieldMarkModel({
    required this.id,
    required this.shapeId,
    required this.area,
  });
}

class FieldMarkVariantModel {
  final String id;
  final String fieldMarkId;
  final String name;

  const FieldMarkVariantModel({
    required this.id,
    required this.fieldMarkId,
    required this.name,
  });
}

class BirdFieldMarkLinkModel {
  final String birdId;
  final String area;
  final String variantId;
  final String? colorHex;

  const BirdFieldMarkLinkModel({
    required this.birdId,
    required this.area,
    required this.variantId,
    this.colorHex,
  });
}

class IdentificationCandidateModel {
  final BirdModel bird;
  double confidence;
  final List<String> matchedFeatures;
  final List<String> mismatchedFeatures;

  IdentificationCandidateModel({
    required this.bird,
    required this.confidence,
    this.matchedFeatures = const [],
    this.mismatchedFeatures = const [],
  });

  int get confidencePercent => (confidence * 100).round().clamp(1, 99);
}

class IdentificationSessionMarkModel {
  final String id;
  final String sessionId;
  final String fieldMarkId;
  final String variantId;
  final String area;
  final String? overlayColorHex;

  const IdentificationSessionMarkModel({
    required this.id,
    required this.sessionId,
    required this.fieldMarkId,
    required this.variantId,
    required this.area,
    this.overlayColorHex,
  });
}

class IdentificationSessionModel {
  final String id;
  final String? userId;
  final String? shapeId;
  final String? locationDisplayName;
  final DateTime observationDate;
  final int? sizeCategory;
  final List<String> selectedFilterCategories;
  final String? winningBirdId;
  final String? winningBirdName;
  final String? winningBirdImage;
  final List<IdentificationSessionMarkModel> marks;
  final List<IdentificationCandidateModel> candidates;
  final DateTime createdAt;

  const IdentificationSessionModel({
    required this.id,
    this.userId,
    this.shapeId,
    this.locationDisplayName,
    required this.observationDate,
    this.sizeCategory,
    this.selectedFilterCategories = const [],
    this.winningBirdId,
    this.winningBirdName,
    this.winningBirdImage,
    this.marks = const [],
    this.candidates = const [],
    required this.createdAt,
  });
}
