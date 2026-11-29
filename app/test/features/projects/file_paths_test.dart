import 'package:flutter_test/flutter_test.dart';
import 'package:ipmapp/features/projects/logic/file_paths.dart';

void main() {
  test('project file path is firm/projects/project/id.ext with a lower-case extension', () {
    expect(projectFilePath('f', 'p', 'u', 'Site Photo.JPG'), 'f/projects/p/u.jpg');
    expect(projectFilePath('f', 'p', 'u', 'drawing'), 'f/projects/p/u.bin');
  });
}
