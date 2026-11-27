class WalletInfo {
  final int vp;
  final int rp;
  final int kc;

  const WalletInfo({required this.vp, required this.rp, required this.kc});
}

class SkinItem {
  final String uuid;
  final String name;
  final String iconUrl;
  final String priceText;
  final String subText;
  final bool isSkin;

  const SkinItem({
    required this.uuid,
    required this.name,
    required this.iconUrl,
    required this.priceText,
    this.subText = '',
    this.isSkin = false,
  });
}

class SkinChroma {
  final String name;
  final String iconUrl;
  final String swatchUrl;
  final String videoUrl;
  final int rpCost;

  const SkinChroma({
    required this.name,
    required this.iconUrl,
    required this.swatchUrl,
    required this.videoUrl,
    required this.rpCost,
  });
}

class SkinLevel {
  final int levelNumber;
  final String name;
  final String iconUrl;
  final String videoUrl;
  final int rpCost;

  const SkinLevel({
    required this.levelNumber,
    required this.name,
    required this.iconUrl,
    required this.videoUrl,
    required this.rpCost,
  });
}

class SkinFullDetails {
  final String name;
  final List<SkinChroma> chromas;
  final List<SkinLevel> levels;

  const SkinFullDetails({
    required this.name,
    required this.chromas,
    required this.levels,
  });
}

class WeaponSkinEntry {
  final SkinItem skinItem;
  final SkinFullDetails fullDetails;
  final bool isOwned;
  final String contentTierUuid;
  final bool canAppearInStore;
  final String themeUuid;

  const WeaponSkinEntry({
    required this.skinItem,
    required this.fullDetails,
    required this.isOwned,
    this.contentTierUuid = '',
    this.canAppearInStore = false,
    this.themeUuid = '',
  });
}

class WeaponItem {
  final String uuid;
  final String name;
  final String categoryName;
  final String defaultIconUrl;
  final String equippedIconUrl;
  final int ownedCount;
  final List<WeaponSkinEntry> skins;

  const WeaponItem({
    required this.uuid,
    required this.name,
    required this.categoryName,
    required this.defaultIconUrl,
    required this.equippedIconUrl,
    required this.ownedCount,
    required this.skins,
  });
}

class SkinSetItem {
  final String themeUuid;
  final String name;
  final String englishName;
  final String bannerUrl;
  final String contentTierUuid;
  final List<WeaponSkinEntry> skins;

  const SkinSetItem({
    required this.themeUuid,
    required this.name,
    required this.englishName,
    required this.bannerUrl,
    required this.contentTierUuid,
    required this.skins,
  });
}

class KillSoundItem {
  final String label;
  final String url;

  const KillSoundItem({required this.label, required this.url});
}

class StoreData {
  final WalletInfo wallet;
  final List<SkinItem> dailySkins;
  final int dailyRemainingSeconds;
  final List<SkinItem> bundles;
  final int bundleRemainingSeconds;
  final List<SkinItem> accessories;
  final int accessoryRemainingSeconds;
  final List<SkinItem> nightMarket;
  final int nightMarketRemainingSeconds;
  final Set<String> ownedSkinLevelIds;
  final Set<String> ownedCardIds;
  final Set<String> ownedTitleIds;
  final Set<String> ownedSprayIds;
  final Set<String> ownedBuddyIds;
  final Map<String, String> equippedChromaByWeapon;
  final String equippedCardId;
  final String equippedTitleId;
  final Set<String> equippedSprayIds;
  final Set<String> equippedBuddyIds;

  const StoreData({
    required this.wallet,
    required this.dailySkins,
    required this.dailyRemainingSeconds,
    required this.bundles,
    required this.bundleRemainingSeconds,
    required this.accessories,
    required this.accessoryRemainingSeconds,
    required this.nightMarket,
    required this.nightMarketRemainingSeconds,
    required this.ownedSkinLevelIds,
    required this.ownedCardIds,
    required this.ownedTitleIds,
    required this.ownedSprayIds,
    required this.ownedBuddyIds,
    required this.equippedChromaByWeapon,
    required this.equippedCardId,
    required this.equippedTitleId,
    required this.equippedSprayIds,
    required this.equippedBuddyIds,
  });
}

class TrackedSkin {
  final String name;
  final String iconUrl;

  const TrackedSkin({required this.name, required this.iconUrl});

  Map<String, dynamic> toJson() => {'name': name, 'iconUrl': iconUrl};

  factory TrackedSkin.fromJson(Map<String, dynamic> json) {
    return TrackedSkin(
      name: (json['name'] as String?) ?? '',
      iconUrl: (json['iconUrl'] as String?) ?? '',
    );
  }
}