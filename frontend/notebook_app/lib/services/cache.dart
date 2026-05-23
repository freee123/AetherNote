import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';

CacheManager? imageCacheManager;

Future<void> initImageCache() async {
  final appDir = await getApplicationSupportDirectory();
  imageCacheManager = CacheManager.custom(Config(
    'note_images',
    stalePeriod: const Duration(days: 30),
    maxNrOfCacheObjects: 500,
    repo: JsonCacheInfoRepository(path: '${appDir.path}/image_cache/data.json'),
    fileService: HttpFileService(),
  ));
}
