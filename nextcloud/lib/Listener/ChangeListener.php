<?php
namespace OCA\ContentLake\Listener;
use OCP\EventDispatcher\{Event, IEventListener};
class ChangeListener implements IEventListener {
  public function handle(Event $e): void {
    $r = ['t' => microtime(true), 'event' => (new \ReflectionClass($e))->getShortName()];
    try {
      if ($e instanceof \OCP\Files\Events\Node\AbstractNodesEvent) { $r['source'] = $this->n($e->getSource()); $r['target'] = $this->n($e->getTarget()); }
      elseif ($e instanceof \OCP\Files\Events\Node\AbstractNodeEvent) { $r['node'] = $this->n($e->getNode()); }
      elseif ($e instanceof \OCP\Share\Events\ShareCreatedEvent || $e instanceof \OCP\Share\Events\ShareDeletedEvent) {
        $s = $e->getShare(); $r['share'] = ['id' => $s->getId(), 'type' => $s->getShareType(), 'with' => $s->getSharedWith(), 'fileId' => $s->getNodeId(), 'owner' => $s->getShareOwner()];
      } elseif ($e instanceof \OCP\Group\Events\UserAddedEvent || $e instanceof \OCP\Group\Events\UserRemovedEvent) {
        $r['group'] = $e->getGroup()->getGID(); $r['user'] = $e->getUser()->getUID();
      } elseif ($e instanceof \OCP\Log\Audit\CriticalActionPerformedEvent) {
        $m = $e->getLogMessage(); if (!preg_match('/groupfolder|acl|permission/i', $m)) return;
        $r['audit'] = vsprintf(str_replace('%d', '%s', $m), array_map(fn($p) => is_scalar($p) ? $p : json_encode($p), $e->getParameters()));
      }
    } catch (\Throwable $t) { $r['err'] = $t->getMessage(); }
    file_put_contents('/tmp/cl-changes.jsonl', json_encode($r) . "\n", FILE_APPEND | LOCK_EX);
  }
  private function n($n): array { try { return ['id' => $n->getId(), 'path' => $n->getPath()]; } catch (\Throwable $t) { return ['path' => $n->getPath()]; } }
}
