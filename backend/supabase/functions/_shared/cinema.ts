export function positiveId(value: unknown): number {
  if (
    typeof value !== "number" || !Number.isSafeInteger(value) || value <= 0 ||
    value > 2147483647
  ) throw Error("Titre invalide.");
  return value;
}
const text = (v: unknown, n: number) =>
  typeof v === "string" ? v.slice(0, n) : "";
const image = (v: unknown) =>
  typeof v === "string" && /^\/[a-zA-Z0-9_-]+\.(jpg|png|webp)$/.test(v)
    ? v
    : null;
export type MediaType = "movie" | "tv";
export function movieData(
  raw: Record<string, unknown>,
  type: MediaType = "movie",
) {
  const sourceId = positiveId(raw.id);
  const runtime = type === "tv"
    ? (Array.isArray(raw.episode_run_time)
      ? raw.episode_run_time.find((n) => typeof n === "number" && n > 0)
      : null)
    : raw.runtime;
  const count = (v: unknown) =>
    typeof v === "number" && Number.isInteger(v) && v >= 0 ? v : null;
  return {
    id: type === "tv" ? -sourceId : sourceId,
    source_id: sourceId,
    media_type: type,
    title: text(type === "tv" ? raw.name : raw.title, 300) ||
      text(type === "tv" ? raw.original_name : raw.original_title, 300),
    overview: text(raw.overview, 8000),
    poster_path: image(raw.poster_path),
    backdrop_path: image(raw.backdrop_path),
    year: text(type === "tv" ? raw.first_air_date : raw.release_date, 10).slice(
      0,
      4,
    ),
    runtime: typeof runtime === "number" && runtime > 0 && runtime < 10000
      ? Math.round(runtime)
      : null,
    seasons: type === "tv" ? count(raw.number_of_seasons) : null,
    episodes: type === "tv" ? count(raw.number_of_episodes) : null,
    genres: Array.isArray(raw.genres)
      ? raw.genres.slice(0, 20).map((g) =>
        text((g as Record<string, unknown>).name, 80)
      ).filter(Boolean)
      : [],
    adult: raw.adult === true,
  };
}
export function cinemaRequest(body: Record<string, unknown>) {
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    throw Error("Requête invalide.");
  }
  if (body.action === "refresh") return { action: "refresh" as const };
  // Negative collection ids are understood for compatibility with older clients.
  const type = body.media_type ??
    (typeof body.id === "number" && body.id < 0 ? "tv" : "movie");
  if (type !== "movie" && type !== "tv") throw Error("Type invalide.");
  const mediaType: MediaType = type;
  if (body.action === "search") {
    const query = text(body.query, 101).trim();
    const page = body.page ?? 1;
    if (
      query.length < 2 || query.length > 100 || typeof page !== "number" ||
      !Number.isInteger(page) || page < 1 || page > 20
    ) throw Error("Recherche invalide.");
    return { action: "search" as const, query, page, mediaType };
  }
  if (body.action === "add" || body.action === "details") {
    return {
      action: body.action as "add" | "details",
      id: positiveId(typeof body.id === "number" ? Math.abs(body.id) : body.id),
      mediaType,
    };
  }
  throw Error("Action inconnue.");
}
