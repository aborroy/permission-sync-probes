<?php
namespace OCA\ContentLake\AppInfo;
use OCA\ContentLake\Listener\ChangeListener;
use OCP\AppFramework\App;
use OCP\AppFramework\Bootstrap\{IBootContext, IBootstrap, IRegistrationContext};
class Application extends App implements IBootstrap {
  public function __construct() { parent::__construct('contentlake'); }
  public function register(IRegistrationContext $c): void {
    foreach ([
      \OCP\Files\Events\Node\NodeCreatedEvent::class, \OCP\Files\Events\Node\NodeWrittenEvent::class,
      \OCP\Files\Events\Node\NodeDeletedEvent::class, \OCP\Files\Events\Node\NodeRenamedEvent::class,
      \OCP\Share\Events\ShareCreatedEvent::class, \OCP\Share\Events\ShareDeletedEvent::class,
      \OCP\Group\Events\UserAddedEvent::class, \OCP\Group\Events\UserRemovedEvent::class,
      \OCP\Log\Audit\CriticalActionPerformedEvent::class,
    ] as $e) { $c->registerEventListener($e, ChangeListener::class); }
  }
  public function boot(IBootContext $c): void {}
}
