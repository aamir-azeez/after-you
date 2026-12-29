/**
 * Which of a room's two phones read something older apps cannot (packed turns, quick chat, the newer abilities): one small
 * table per thing, a row per seat, no player id. A create or join notes its seat; a room made without the phones' headers
 * (the match queue builds both seats on the server) notes each seat at that phone's first read. Once both seats are in,
 * the room reads it for good. A "no" is kept too, until a seat is noted or the room is restored (forgetSeatReaders).
 */
export type Seat = "host" | "guest";
export type SeatReaders = {
  /** Inside the create or join transaction. */
  note(storage: DurableObjectStorage, seat: Seat): void;
  /** On a read or turn reply: once per seat while this room is held in memory. */
  noteOnce(storage: DurableObjectStorage, seat: Seat): void;
  both(storage: DurableObjectStorage): boolean;
};

/** What this object has read of its seat tables, by table: whether both are in, and the seats noteOnce noted. */
const memory = new WeakMap<DurableObjectStorage, Map<string, { both?: boolean; seats: Set<Seat> }>>();
export function forgetSeatReaders(storage: DurableObjectStorage): void { memory.delete(storage); }

export function seatReaders(name: string): SeatReaders {
  const schema = `CREATE TABLE IF NOT EXISTS ${name} (seat TEXT PRIMARY KEY CHECK(seat IN ('host','guest')))`;
  const held = (storage: DurableObjectStorage) => {
    let tables = memory.get(storage);
    if (!tables) memory.set(storage, tables = new Map());
    let table = tables.get(name);
    if (!table) tables.set(name, table = { seats: new Set() });
    return table;
  };
  const note = (storage: DurableObjectStorage, seat: Seat) => {
    storage.sql.exec(schema);
    storage.sql.exec(`INSERT OR IGNORE INTO ${name} VALUES (?)`, seat);
    // Both in never changes back; a "no" may have.
    const table = held(storage);
    if (!table.both) delete table.both;
  };
  return {
    note,
    noteOnce(storage, seat) {
      const table = held(storage);
      if (table.both || table.seats.has(seat)) return;
      table.seats.add(seat);
      note(storage, seat);
    },
    both(storage) {
      const table = held(storage);
      if (table.both === undefined) {
        try { table.both = storage.sql.exec<{ n: number }>(`SELECT COUNT(*) AS n FROM ${name}`).one().n === 2; } catch { table.both = false; }
      }
      return table.both;
    }
  };
}
