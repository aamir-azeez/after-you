import { digest } from "./protocol";
import { lookText, type Look } from "./pollen/catalog";

/** The look's 8 character hash and the ids it hashes, the shape of the `outfit` field on friends rows and profiles (game/presentation/kit/outfit_picture.gd). */
export async function outfitOf(look: Look): Promise<{ h: string; ids: Look }> { return { h: (await digest(lookText(look))).slice(0, 8), ids: look }; }
