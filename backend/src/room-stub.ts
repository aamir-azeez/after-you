/** The room object that holds a room of this API version: legacy (1) and relay (2) rooms live in separate namespaces. */
export function roomStub(env: Env, apiVersion: number, roomId: string) {
  return apiVersion === 1 ? env.ROOMS.getByName(roomId) : env.ROOMS_V2.getByName(roomId);
}
