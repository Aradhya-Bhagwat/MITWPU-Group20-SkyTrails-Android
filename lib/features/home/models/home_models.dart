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

class UpcomingBirdUI {
  final String imageName;
  final String title;
  final String date;
  final String? ebirdSpeciesCode;

  const UpcomingBirdUI({
    required this.imageName,
    required this.title,
    required this.date,
    this.ebirdSpeciesCode,
  });
}

class PopularSpotUI {
  final String id;
  final String imageName;
  final String title;
  final String location;
  final double? latitude;
  final double? longitude;
  final int speciesCount;
  final double? radius;

  const PopularSpotUI({
    required this.id,
    required this.imageName,
    required this.title,
    required this.location,
    this.latitude,
    this.longitude,
    required this.speciesCount,
    this.radius,
  });
}

class BirdSpeciesDisplay {
  final String birdName;
  final String birdImageName;
  final int sightabilityPercent;
  final String? weekNumber;
  final String? residencyStatus;
  final String? ebirdSpeciesCode;

  const BirdSpeciesDisplay({
    required this.birdName,
    required this.birdImageName,
    required this.sightabilityPercent,
    this.weekNumber,
    this.residencyStatus,
    this.ebirdSpeciesCode,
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

class HomeScreenData {
  final HotspotPrediction? areaCard;
  final List<UpcomingBirdUI> upcomingBirds;
  final List<PopularSpotUI> spots;
  final List<NewsItem> news;
  final String? errorMessage;

  const HomeScreenData({
    this.areaCard,
    required this.upcomingBirds,
    required this.spots,
    required this.news,
    this.errorMessage,
  });
}
