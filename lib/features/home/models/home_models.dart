// Domain & UI models for the Home screen, matching iOS `HomeDomainModels.swift` & `HomeDTOs.swift`.

class NewsItem {
  final String title;
  final String summary;
  final String link;
  final String imageName;
  final String? sourceName;
  final String? publishedAt;

  const NewsItem({
    required this.title,
    required this.summary,
    required this.link,
    required this.imageName,
    this.sourceName,
    this.publishedAt,
  });

  factory NewsItem.fromJson(Map<String, dynamic> json) => NewsItem(
        title: (json['title'] ?? '').toString(),
        summary: (json['summary'] ?? '').toString(),
        link: (json['link'] ?? '').toString(),
        imageName: (json['imageName'] ?? '').toString(),
        sourceName: json['sourceName']?.toString(),
        publishedAt: json['publishedAt']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'title': title,
        'summary': summary,
        'link': link,
        'imageName': imageName,
        'sourceName': sourceName,
        'publishedAt': publishedAt,
      };
}

enum SpotSortOption {
  nameAZ('Name (A-Z)'),
  nameZA('Name (Z-A)'),
  findingHigh('Finding % (High)'),
  findingLow('Finding % (Low)');

  final String label;
  const SpotSortOption(this.label);
}

class UpcomingBirdUI {
  final String imageName;
  final String title;
  final String date;
  final String? ebirdSpeciesCode;
  final bool isWatchlist;
  final Map<String, int>? weekScores;
  final int? peakWeek;
  final List<int>? allWeekNumbers;

  const UpcomingBirdUI({
    required this.imageName,
    required this.title,
    required this.date,
    this.ebirdSpeciesCode,
    this.isWatchlist = false,
    this.weekScores,
    this.peakWeek,
    this.allWeekNumbers,
  });
}

class PopularSpotUI {
  final String id;
  final String? hotspotId;
  final String imageName;
  final String title;
  final String location;
  final double? latitude;
  final double? longitude;
  final int speciesCount;
  final double? radius;
  final double? distanceKm;
  final bool isWatchlist;
  final List<FinalPredictionResult> preliminarySpecies;

  const PopularSpotUI({
    required this.id,
    this.hotspotId,
    required this.imageName,
    required this.title,
    required this.location,
    this.latitude,
    this.longitude,
    required this.speciesCount,
    this.radius,
    this.distanceKm,
    this.isWatchlist = false,
    this.preliminarySpecies = const [],
  });

  PopularSpotUI copyWith({
    String? id,
    String? hotspotId,
    String? imageName,
    String? title,
    String? location,
    double? latitude,
    double? longitude,
    int? speciesCount,
    double? radius,
    double? distanceKm,
    bool? isWatchlist,
    List<FinalPredictionResult>? preliminarySpecies,
  }) {
    return PopularSpotUI(
      id: id ?? this.id,
      hotspotId: hotspotId ?? this.hotspotId,
      imageName: imageName ?? this.imageName,
      title: title ?? this.title,
      location: location ?? this.location,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      speciesCount: speciesCount ?? this.speciesCount,
      radius: radius ?? this.radius,
      distanceKm: distanceKm ?? this.distanceKm,
      isWatchlist: isWatchlist ?? this.isWatchlist,
      preliminarySpecies: preliminarySpecies ?? this.preliminarySpecies,
    );
  }
}

class BirdSpeciesDisplay {
  final String birdName;
  final String birdImageName;
  final int sightabilityPercent;
  final String? weekNumber;
  final String? residencyStatus;
  final String? ebirdSpeciesCode;
  final Map<String, int>? weekScores;
  final int? peakWeek;
  final List<int>? allWeekNumbers;

  const BirdSpeciesDisplay({
    required this.birdName,
    required this.birdImageName,
    required this.sightabilityPercent,
    this.weekNumber,
    this.residencyStatus,
    this.ebirdSpeciesCode,
    this.weekScores,
    this.peakWeek,
    this.allWeekNumbers,
  });
}

class HotspotPrediction {
  final String placeName;
  final String locationDetail;
  final String weekNumber;
  final int speciesCount;
  final String distanceString;
  final String dateRange;
  final String terrainTag;
  final String seasonTag;
  final double lat;
  final double lon;
  final double pinRadiusKm;
  final List<BirdSpeciesDisplay> birdSpecies;

  const HotspotPrediction({
    required this.placeName,
    required this.locationDetail,
    required this.weekNumber,
    required this.speciesCount,
    required this.distanceString,
    required this.dateRange,
    required this.terrainTag,
    required this.seasonTag,
    required this.lat,
    required this.lon,
    required this.pinRadiusKm,
    required this.birdSpecies,
  });
}

class PredictionInputData {
  final String locationName;
  final String? locationDetail;
  final double? latitude;
  final double? longitude;
  final int areaValueKm;
  final DateTime startDate;
  final DateTime endDate;
  final String? hotspotId;

  const PredictionInputData({
    required this.locationName,
    this.locationDetail,
    this.latitude,
    this.longitude,
    this.areaValueKm = 5,
    required this.startDate,
    required this.endDate,
    this.hotspotId,
  });

  PredictionInputData copyWith({
    String? locationName,
    String? locationDetail,
    double? latitude,
    double? longitude,
    int? areaValueKm,
    DateTime? startDate,
    DateTime? endDate,
    String? hotspotId,
  }) {
    return PredictionInputData(
      locationName: locationName ?? this.locationName,
      locationDetail: locationDetail ?? this.locationDetail,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      areaValueKm: areaValueKm ?? this.areaValueKm,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      hotspotId: hotspotId ?? this.hotspotId,
    );
  }
}

class FinalPredictionResult {
  final String birdName;
  final String imageName;
  final String likelySpot;
  final int matchedInputIndex;
  final double? lat;
  final double? lon;
  final int spottingProbability;
  final String? weekNumber;
  final String? residencyStatus;
  final String? ebirdSpeciesCode;
  final Map<String, int>? weekScores;
  final int? peakWeek;
  final List<int>? allWeekNumbers;
  final bool isLoadingLiveData;

  const FinalPredictionResult({
    required this.birdName,
    required this.imageName,
    required this.likelySpot,
    required this.matchedInputIndex,
    this.lat,
    this.lon,
    required this.spottingProbability,
    this.weekNumber,
    this.residencyStatus,
    this.ebirdSpeciesCode,
    this.weekScores,
    this.peakWeek,
    this.allWeekNumbers,
    this.isLoadingLiveData = false,
  });
}

class BirdDateInput {
  final String birdId;
  final String commonName;
  final String imageName;
  final String? ebirdSpeciesCode;
  final DateTime startDate;
  final DateTime endDate;

  const BirdDateInput({
    required this.birdId,
    required this.commonName,
    required this.imageName,
    this.ebirdSpeciesCode,
    required this.startDate,
    required this.endDate,
  });

  BirdDateInput copyWith({
    String? birdId,
    String? commonName,
    String? imageName,
    String? ebirdSpeciesCode,
    DateTime? startDate,
    DateTime? endDate,
  }) {
    return BirdDateInput(
      birdId: birdId ?? this.birdId,
      commonName: commonName ?? this.commonName,
      imageName: imageName ?? this.imageName,
      ebirdSpeciesCode: ebirdSpeciesCode ?? this.ebirdSpeciesCode,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
    );
  }
}

class MigrationTrajectoryPoint {
  final double lat;
  final double lon;
  final int week;
  final String month;
  final String location;
  final String species;

  const MigrationTrajectoryPoint({
    required this.lat,
    required this.lon,
    required this.week,
    required this.month,
    required this.location,
    required this.species,
  });
}

class BirdReferenceInfo {
  final String? birdId;
  final String commonName;
  final String? scientificName;
  final String? ebirdSpeciesCode;
  final String imageName;
  final String? imageUrl;
  final String? family;
  final String? orderName;
  final String? conservationStatus;
  final String? migrationStrategy;
  final String? description;
  final String? fieldMarks;
  final String? habitat;
  final String? behavior;
  final String? similarSpecies;
  final String? notes;
  final String? sourceUrl;

  const BirdReferenceInfo({
    this.birdId,
    required this.commonName,
    this.scientificName,
    this.ebirdSpeciesCode,
    required this.imageName,
    this.imageUrl,
    this.family,
    this.orderName,
    this.conservationStatus,
    this.migrationStrategy,
    this.description,
    this.fieldMarks,
    this.habitat,
    this.behavior,
    this.similarSpecies,
    this.notes,
    this.sourceUrl,
  });
}

class HomeScreenData {
  final HotspotPrediction? areaCard;
  final List<UpcomingBirdUI> upcomingBirds;
  final List<UpcomingBirdUI> watchlistUpcomingBirds;
  final List<UpcomingBirdUI> recommendedBirds;
  final List<PopularSpotUI> spots;
  final List<PopularSpotUI> watchlistSpots;
  final List<PopularSpotUI> recommendedSpots;
  final List<BirdSpeciesDisplay> edgeSpecies;
  final List<NewsItem> news;
  final String? errorMessage;

  const HomeScreenData({
    this.areaCard,
    required this.upcomingBirds,
    this.watchlistUpcomingBirds = const [],
    this.recommendedBirds = const [],
    required this.spots,
    this.watchlistSpots = const [],
    this.recommendedSpots = const [],
    this.edgeSpecies = const [],
    required this.news,
    this.errorMessage,
  });
}
