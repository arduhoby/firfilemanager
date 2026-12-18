/// Stable resource identities and conflict-aware lock claims.
library;

enum ResourceAccess { read, write }

enum ResourceScope { self, subtree }

/// A provider-relative path identity. The provider id must identify a concrete
/// connection/profile, not only a protocol, so two SFTP servers never collide.
class OperationResourceKey implements Comparable<OperationResourceKey> {
  factory OperationResourceKey({
    required String providerId,
    required String path,
    bool caseSensitive = true,
  }) => OperationResourceKey._(
    providerId.trim(),
    _normalisePath(path, caseSensitive: caseSensitive),
    caseSensitive,
  );

  const OperationResourceKey._(this.providerId, this.path, this.caseSensitive);

  final String providerId;
  final String path;
  final bool caseSensitive;

  @override
  int compareTo(OperationResourceKey other) {
    final providerComparison = providerId.compareTo(other.providerId);
    if (providerComparison != 0) return providerComparison;
    return path.compareTo(other.path);
  }

  @override
  bool operator ==(Object other) =>
      other is OperationResourceKey &&
      providerId == other.providerId &&
      path == other.path &&
      caseSensitive == other.caseSensitive;

  @override
  int get hashCode => Object.hash(providerId, path, caseSensitive);

  @override
  String toString() => '$providerId:$path';
}

class ResourceClaim implements Comparable<ResourceClaim> {
  const ResourceClaim({
    required this.resource,
    required this.access,
    this.scope = ResourceScope.self,
  });

  final OperationResourceKey resource;
  final ResourceAccess access;
  final ResourceScope scope;

  bool conflictsWith(ResourceClaim other) {
    if (resource.providerId != other.resource.providerId) return false;
    if (!_pathsOverlap(resource, scope, other.resource, other.scope)) {
      return false;
    }
    return access == ResourceAccess.write ||
        other.access == ResourceAccess.write;
  }

  @override
  int compareTo(ResourceClaim other) {
    final keyComparison = resource.compareTo(other.resource);
    if (keyComparison != 0) return keyComparison;
    final scopeComparison = scope.index.compareTo(other.scope.index);
    return scopeComparison != 0
        ? scopeComparison
        : access.index.compareTo(other.access.index);
  }
}

String _normalisePath(String input, {required bool caseSensitive}) {
  var value = input.trim().replaceAll('\\', '/');
  while (value.contains('//')) {
    value = value.replaceAll('//', '/');
  }
  if (value.isEmpty) value = '/';
  if (!value.startsWith('/')) value = '/$value';
  if (value.length > 1 && value.endsWith('/')) {
    value = value.substring(0, value.length - 1);
  }
  return caseSensitive ? value : value.toLowerCase();
}

bool _pathsOverlap(
  OperationResourceKey left,
  ResourceScope leftScope,
  OperationResourceKey right,
  ResourceScope rightScope,
) {
  if (left.path == right.path) return true;
  return (leftScope == ResourceScope.subtree &&
          _isAncestor(left.path, right.path)) ||
      (rightScope == ResourceScope.subtree &&
          _isAncestor(right.path, left.path));
}

bool _isAncestor(String ancestor, String descendant) =>
    ancestor == '/' || descendant.startsWith('$ancestor/');
