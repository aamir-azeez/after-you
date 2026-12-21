extends RefCounted
## The depth bands of a 2D sticker pip, back to front. This is the one place the
## order lives: every drawn part of every item names a band, never a number, and
## the composer (sticker_maker.gd) sorts by rank() and then by declaration order
## (the base pip, then the slots in sticker_art.gd SLOTS order).
##
##   back         behind everything (a pack on the back)
##   body         the torso
##   body_skin    a body skin's marks, clipped to the torso
##   torso_front  worn on the torso, under the head (a scarf)
##   head_back    behind the head (a hood's stem, the leaf, a cap's lining)
##   head         the head
##   head_skin    a body skin's marks, clipped to the head
##   face         marks on the face, under the eyes
##   eyes         the eyes
##   head_front   in front of the head (a hat, a hood, earflaps)
##   front        in front of everything (earflap ties, a pompom)
const ORDER: Array[String] = ["back", "body", "body_skin", "torso_front", "head_back", "head", "head_skin", "face", "eyes", "head_front", "front"]

## Back to front position of `band`, or -1 for a name that is not a band.
static func rank(band: String) -> int:
	return ORDER.find(band)

static func valid(band: String) -> bool:
	return ORDER.has(band)
