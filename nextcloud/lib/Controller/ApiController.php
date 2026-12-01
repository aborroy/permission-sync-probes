<?php
namespace OCA\ContentLake\Controller;
use OCP\AppFramework\Http\Attribute\ApiRoute;
use OCP\AppFramework\Http\DataResponse;
use OCP\AppFramework\OCSController;
use OCP\Files\{IRootFolder, Folder};
use OCP\Files\Config\IUserMountCache;
use OCP\IRequest;
use OCP\Share\IManager;
class ApiController extends OCSController {
  public function __construct(IRequest $r, private IRootFolder $root, private IUserMountCache $mounts, private IManager $shares) { parent::__construct('contentlake', $r); }

  #[ApiRoute(verb: 'GET', url: '/api/v1/access/{fileId}')]
  public function access(int $fileId): DataResponse {
    $candidates = [];
    foreach ($this->mounts->getMountsForFileId($fileId) as $m) { $candidates[$m->getUser()->getUID()] = 'mountcache'; }
    $node = null;
    foreach (array_keys($candidates) as $uid) { $n = $this->root->getUserFolder($uid)->getById($fileId)[0] ?? null; if ($n) { $node = $n; break; } }
    $ownerUid = $node?->getOwner()?->getUID();
    $mp = $node?->getMountPoint();
    if ($mp && method_exists($mp, 'getFolderId')) {
      $fm = \OCP\Server::get(\OCA\GroupFolders\Folder\FolderManager::class);
      $gm = \OCP\Server::get(\OCP\IGroupManager::class);
      foreach (array_keys($fm->getFolder($mp->getFolderId())['groups'] ?? []) as $gid) {
        foreach ($gm->get($gid)?->getUsers() ?? [] as $u) { $candidates[$u->getUID()] = $candidates[$u->getUID()] ?? 'teamfolder:' . $gid; }
      }
    }
    $ownerNode = $ownerUid ? ($this->root->getUserFolder($ownerUid)->getById($fileId)[0] ?? null) : null;
    $al = $ownerNode ? $this->shares->getAccessList($ownerNode, true, false) : [];
    if ($ownerUid) { $candidates[$ownerUid] = $candidates[$ownerUid] ?? 'owner'; }
    foreach ($al['users'] ?? [] as $u) { $candidates[$u] = isset($candidates[$u]) ? 'both' : 'accesslist'; }
    $readers = [];
    foreach ($candidates as $uid => $src) {
      $ok = false;
      foreach ($this->root->getUserFolder($uid)->getById($fileId) as $n) { if ($n->isReadable()) { $ok = true; break; } }
      $readers[$uid] = ['source' => $src, 'readable' => $ok];
    }
    return new DataResponse(['fileId' => $fileId, 'owner' => $ownerUid, 'firstNodePath' => $node?->getPath(), 'readers' => $readers, 'accessList' => $al]);
  }

  #[ApiRoute(verb: 'GET', url: '/api/v1/browse')]
  public function browse(string $user, string $path = '/'): DataResponse {
    $f = $this->root->getUserFolder($user)->get($path);
    $out = [];
    if ($f instanceof Folder) foreach ($f->getDirectoryListing() as $c) $out[] = ['id' => $c->getId(), 'name' => $c->getName(), 'etag' => $c->getEtag(), 'folder' => $c instanceof Folder, 'owner' => $c->getOwner()?->getUID()];
    return new DataResponse($out);
  }
}
