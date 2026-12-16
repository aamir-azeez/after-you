import { DurableObject } from "cloudflare:workers";

/**
 * Held for deploy A of 0.9.0 only: the old public duel list's class stays exported (with its binding) so the live
 * migration chain (public-duels-v1) stays valid and its stored rows stay untouched until the owner runs the
 * public-duels-retired migration (deleted_classes PublicDuelDirectory) after both stores have 0.9.0 live.
 * No code calls it: the list read already answers an empty list (public-routes.ts routePublicDuels).
 */
export class PublicDuelDirectory extends DurableObject<Env> {}
