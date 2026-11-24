import { Timestamp, type DocumentData } from "firebase-admin/firestore";
import { schemas } from "../generated/schemas";
import { type SchemaName, type SchemaTypes, validate } from "../schema/validate";

// The codec sits between Firestore and the schemas (decisions/0006).
//
// In code, instants are ISO strings, exactly as in the schemas and the
// matching engine. In Firestore they are Timestamps, so the console shows
// real times and queries can compare them. The codec converts both ways and
// validates every document both ways, so invalid data never gets in or out:
//
//   encode("shift", shift)        validate, then ISO -> Timestamp
//   decode("shift", id, data)     Timestamp -> ISO, then validate
//
// Encoding is driven by the schema: only fields that are an Instant in the
// schema become Timestamps. A free text that happens to look like a date stays
// text. Decoding turns every Timestamp back into ISO text, since only instants
// are ever written as Timestamps.

export class InvalidDocumentError extends Error {
  constructor(
    readonly schema: SchemaName,
    readonly path: string,
    readonly errors: string[],
  ) {
    super(`${path} is not a valid ${schema}: ${errors.join("; ")}`);
    this.name = "InvalidDocumentError";
  }
}

/** Validates and converts a document for writing to Firestore. */
export function encode<K extends SchemaName>(name: K, value: SchemaTypes[K], path: string = name): DocumentData {
  const result = validate(name, value);
  if (!result.ok) {
    throw new InvalidDocumentError(name, path, result.errors);
  }
  return applyShape(instantShape(name), value) as DocumentData;
}

/** Converts and validates a document read from Firestore. */
export function decode<K extends SchemaName>(name: K, path: string, data: DocumentData | undefined): SchemaTypes[K] {
  const plain = timestampsToIso(data);
  const result = validate(name, plain);
  if (!result.ok) {
    throw new InvalidDocumentError(name, path, result.errors);
  }
  return result.value;
}

/** Every Timestamp, at any depth, becomes an ISO string with milliseconds and Z. */
export function timestampsToIso(value: unknown): unknown {
  if (value instanceof Timestamp) {
    return value.toDate().toISOString();
  }
  if (Array.isArray(value)) {
    return value.map(timestampsToIso);
  }
  if (value !== null && typeof value === "object") {
    return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, timestampsToIso(v)]));
  }
  return value;
}

/** ISO string to Timestamp, for queries such as where("endsAt", ">", isoToTimestamp(now)). */
export function isoToTimestamp(iso: string): Timestamp {
  return Timestamp.fromDate(new Date(iso));
}

// ---------------------------------------------------------------------------
// Where the instants are in each schema.
//
// A Shape is a small tree that mirrors the schema, but only keeps the paths
// that lead to an Instant. For shift it is
//   { object: { startsAt: "instant", endsAt: "instant", deadlineAt: "instant", ... } }
// and for assignment it reaches into feedback: { object: { feedback: { object: { givenAt: "instant" } } } }.

export type Shape = "instant" | { object: Record<string, Shape> } | { array: Shape } | null;

const INSTANT = "https://schema.innhopp.no/common.schema.json#/$defs/Instant";

type Json = Record<string, unknown>;

const allSchemas = schemas as unknown as readonly Json[];
const byId = new Map(allSchemas.map((s) => [s.$id as string, s]));
const shapeCache = new Map<SchemaName, Shape>();

/** The instant shape of a collection schema, computed once and cached. */
export function instantShape(name: SchemaName): Shape {
  let shape = shapeCache.get(name);
  if (shape === undefined) {
    const id = `https://schema.innhopp.no/${name}.schema.json`;
    const schema = byId.get(id);
    if (schema === undefined) {
      throw new Error(`No schema ${id}`);
    }
    shape = shapeOf(schema, id);
    shapeCache.set(name, shape);
  }
  return shape;
}

/** Walks one schema node. base is the $id of the file the node is in, for resolving $ref. */
function shapeOf(node: Json, base: string): Shape {
  if (typeof node.$ref === "string") {
    const url = new URL(node.$ref, base);
    if (url.href === INSTANT) {
      return "instant";
    }
    const file = url.href.split("#")[0]!;
    const target = byId.get(file);
    if (target === undefined) {
      throw new Error(`Cannot resolve ${url.href}`);
    }
    return shapeOf(followPointer(target, url.hash), file);
  }

  let shape: Shape = null;
  for (const key of ["anyOf", "oneOf"] as const) {
    const branches = node[key];
    if (Array.isArray(branches)) {
      for (const branch of branches as Json[]) {
        shape = merge(shape, shapeOf(branch, base));
      }
    }
  }
  if (node.properties !== undefined) {
    const props: Record<string, Shape> = {};
    for (const [key, child] of Object.entries(node.properties as Record<string, Json>)) {
      const childShape = shapeOf(child, base);
      if (childShape !== null) {
        props[key] = childShape;
      }
    }
    if (Object.keys(props).length > 0) {
      shape = merge(shape, { object: props });
    }
  }
  if (node.items !== undefined) {
    const items = shapeOf(node.items as Json, base);
    if (items !== null) {
      shape = merge(shape, { array: items });
    }
  }
  return shape;
}

function followPointer(schema: Json, hash: string): Json {
  let node: unknown = schema;
  for (const part of hash.replace(/^#\/?/, "").split("/").filter((p) => p !== "")) {
    node = (node as Json)[decodeURIComponent(part)];
  }
  return node as Json;
}

/** Branches of anyOf and oneOf are merged: a path is an instant if any branch says so. */
function merge(a: Shape, b: Shape): Shape {
  if (a === null) return b;
  if (b === null) return a;
  if (a === "instant" || b === "instant") return "instant";
  if ("object" in a && "object" in b) {
    const props = { ...a.object };
    for (const [key, shape] of Object.entries(b.object)) {
      props[key] = merge(props[key] ?? null, shape);
    }
    return { object: props };
  }
  if ("array" in a && "array" in b) {
    return { array: merge(a.array, b.array) };
  }
  throw new Error("Schema mixes objects and arrays in one field");
}

/** Converts the instants in value along shape. Everything else is copied as it is. */
export function applyShape(shape: Shape, value: unknown): unknown {
  if (shape === null || value === null || value === undefined) {
    return value;
  }
  if (shape === "instant") {
    return typeof value === "string" ? isoToTimestamp(value) : value;
  }
  if ("array" in shape) {
    return Array.isArray(value) ? value.map((v) => applyShape(shape.array, v)) : value;
  }
  if (typeof value !== "object" || Array.isArray(value)) {
    return value;
  }
  return Object.fromEntries(
    Object.entries(value).map(([key, v]) => [key, applyShape(shape.object[key] ?? null, v)]),
  );
}
