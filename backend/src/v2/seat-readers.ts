import type { LazyTable } from "../storage-schema";

/**
 * Which of a room's two phones read something older apps cannot (packed turns, quick chat, the newer abilities): one small
 * table per thing, a row per seat, no player id. A create or join notes its seat; a room made without the phones' headers
 * (the match queue builds both seats on the server) notes each seat at that phone's first read. Once both seats are in,
 * the room reads it for good.
 */
export type Seat = "host" | "guest";
export type SeatReaders = {
  table: LazyTable;
  /** Inside the create or join transaction. */
  note(storage: DurableObjectStorage, seat: Seat): void;
  /** On a read or turn reply: once per seat while this room is held in memory. */
  noteOnce(storage: DurableObjectStorage, seat: Seat): void;
  both(storage: DurableObjectStorage): boolean;
};

export function seatReaders(name: string): SeatReaders {
  const table: LazyTable = { name, schema: `CREATE TABLE ${name} (seat TEXT PRIMARY KEY CHECK(seat IN ('host','guest')))`, maxRows: 2 };
  /** Rooms already known to have both: that never changes back. */
  const known = new WeakSet<DurableObjectStorage>(), seen = new WeakMap<DurableObjectStorage, Set<Seat>>();
  const note = (storage: DurableObjectStorage, seat: Seat) => {
    storage.sql.exec(table.schema.replace("CREATE TABLE ", "CREATE TABLE IF NOT EXISTS "));
    storage.sql.exec(`INSERT OR IGNORE INTO ${name} VALUES (?)`, seat);
  };
  return {
    table, note,
    noteOnce(storage, seat) {
      let seats = seen.get(storage);
      if (!seats) seen.set(storage, seats = new Set());
      if (seats.has(seat) || known.has(storage)) return;
      seats.add(seat);
      note(storage, seat);
    },
    both(storage) {
      if (known.has(storage)) return true;
      let readers = 0;
      try { readers = storage.sql.exec<{ n: number }>(`SELECT COUNT(*) AS n FROM ${name}`).one().n; } catch { return false; }
      if (readers === 2) known.add(storage);
      return readers === 2;
    }
  };
}
