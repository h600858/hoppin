import type {
  DocumentData,
  DocumentReference,
  Firestore,
  Query,
  Transaction,
} from "firebase-admin/firestore";
import type { SchemaName, SchemaTypes } from "../schema/validate";
import { decode, encode, InvalidDocumentError } from "./codec";

// Typed reads and writes. Everything that touches Firestore in functions goes
// through these, so every document passes the codec (and the schema) on the
// way in and out.
//
// Reads take an optional transaction. Inside a transaction every read must
// come before the first write: Firestore requires it, and it is also what
// makes first come first served correct (rule 5).

/** A document with its ID next to the data (decisions/0006). */
export interface Doc<T> {
  id: string;
  data: T;
}

/** What both a Transaction and a WriteBatch can do. */
export interface DocWriter {
  set(ref: DocumentReference, data: DocumentData): unknown;
  create(ref: DocumentReference, data: DocumentData): unknown;
}

export async function readDoc<K extends SchemaName>(
  name: K,
  ref: DocumentReference,
  tx?: Transaction,
): Promise<Doc<SchemaTypes[K]> | null> {
  const snap = tx ? await tx.get(ref) : await ref.get();
  if (!snap.exists) {
    return null;
  }
  return { id: snap.id, data: decode(name, ref.path, snap.data()) };
}

/** Reads many documents in one round trip. Missing documents are left out. */
export async function readDocs<K extends SchemaName>(
  db: Firestore,
  name: K,
  refs: DocumentReference[],
  tx?: Transaction,
): Promise<Doc<SchemaTypes[K]>[]> {
  if (refs.length === 0) {
    return [];
  }
  const snaps = tx ? await tx.getAll(...refs) : await db.getAll(...refs);
  return snaps
    .filter((snap) => snap.exists)
    .map((snap) => ({ id: snap.id, data: decode(name, snap.ref.path, snap.data()) }));
}

export async function readQuery<K extends SchemaName>(
  name: K,
  query: Query,
  tx?: Transaction,
): Promise<Doc<SchemaTypes[K]>[]> {
  const snap = tx ? await tx.get(query) : await query.get();
  return snap.docs.map((d) => ({ id: d.id, data: decode(name, d.ref.path, d.data()) }));
}

/**
 * Like readQuery, but a document that breaks the schema is left out instead
 * of failing the whole read. Its path is returned in invalid, so the caller
 * can log it. For reads where one bad document must not stop everything, like
 * the candidate pool in matching. Everywhere else, use readQuery and fail.
 */
export async function readQueryTolerant<K extends SchemaName>(
  name: K,
  query: Query,
  tx?: Transaction,
): Promise<{ docs: Doc<SchemaTypes[K]>[]; invalid: InvalidDocumentError[] }> {
  const snap = tx ? await tx.get(query) : await query.get();
  const docs: Doc<SchemaTypes[K]>[] = [];
  const invalid: InvalidDocumentError[] = [];
  for (const d of snap.docs) {
    try {
      docs.push({ id: d.id, data: decode(name, d.ref.path, d.data()) });
    } catch (error) {
      if (!(error instanceof InvalidDocumentError)) {
        throw error;
      }
      invalid.push(error);
    }
  }
  return { docs, invalid };
}

/** Writes the whole document. Every write is a full, validated document. */
export function writeDoc<K extends SchemaName>(
  writer: DocWriter,
  name: K,
  ref: DocumentReference,
  value: SchemaTypes[K],
): void {
  writer.set(ref, encode(name, value, ref.path));
}

/** Like writeDoc, but fails the transaction if the document already exists. */
export function createDoc<K extends SchemaName>(
  writer: DocWriter,
  name: K,
  ref: DocumentReference,
  value: SchemaTypes[K],
): void {
  writer.create(ref, encode(name, value, ref.path));
}
