import Ajv2020, { type ErrorObject } from "ajv/dist/2020";
import addFormats from "ajv-formats";
import { schemas } from "../generated/schemas";
import type {
  Absence,
  CloseAdminTaskRequest,
  CloseAdminTaskResponse,
  ConfigVersion,
  CreateAbsenceRequest,
  CreateAbsenceResponse,
  SetSubstituteStatusRequest,
  SetSubstituteStatusResponse,
  SubstituteFiguresRequest,
  SubstituteFiguresResponse,
  UpdateSchoolConfigRequest,
  UpdateSchoolConfigResponse,
  UpsertSubstituteRequest,
  UpsertSubstituteResponse,
  MarkOfferOpenedRequest,
  MarkOfferOpenedResponse,
  UpdatePreferencesRequest,
  UpdatePreferencesResponse,
  SetUnavailableRequest,
  SetUnavailableResponse,
  RemoveUnavailableRequest,
  RemoveUnavailableResponse,
  MyDataRequest,
  MyDataResponse,
  MyDataShift,
  AdminTask,
  AssignManuallyRequest,
  AssignManuallyResponse,
  ResolveEscalationRequest,
  ResolveEscalationResponse,
  SendNewWaveRequest,
  SendNewWaveResponse,
  Assignment,
  AuthClaims,
  Availability,
  CallResult,
  ClaimShiftRequest,
  ClaimShiftResponse,
  Decision,
  DevClock,
  DeclineOfferRequest,
  DeclineOfferResponse,
  Escalation,
  LinkAccountRequest,
  LinkAccountResponse,
  Message,
  Offer,
  PushToken,
  RegisterPushTokenRequest,
  RegisterPushTokenResponse,
  RunMatchingNowRequest,
  RunMatchingNowResponse,
  School,
  SchoolConfig,
  Shift,
  ShiftEvent,
  ShortLink,
  Staff,
  Substitute,
  SubstituteStats,
  Tenant,
  TimetableEntry,
  UndoClaimRequest,
  UndoClaimResponse,
  ReportAbsenceRequest,
  ReportAbsenceResponse,
  WithdrawAbsenceRequest,
  WithdrawAbsenceResponse,
} from "../generated/types";

/** Maps each collection schema to its generated TypeScript type. */
export interface SchemaTypes {
  tenant: Tenant;
  school: School;
  schoolConfig: SchoolConfig;
  configVersion: ConfigVersion;
  staff: Staff;
  substitute: Substitute;
  substituteStats: SubstituteStats;
  timetableEntry: TimetableEntry;
  absence: Absence;
  shift: Shift;
  shiftEvent: ShiftEvent;
  offer: Offer;
  assignment: Assignment;
  availability: Availability;
  decision: Decision;
  escalation: Escalation;
  callResult: CallResult;
  adminTask: AdminTask;
  devClock: DevClock;
  message: Message;
  pushToken: PushToken;
  shortLink: ShortLink;
}

export type SchemaName = keyof SchemaTypes;

/** Maps each definition in callables.json to its generated TypeScript type. */
export interface CallableTypes {
  ClaimShiftRequest: ClaimShiftRequest;
  ClaimShiftResponse: ClaimShiftResponse;
  UndoClaimRequest: UndoClaimRequest;
  UndoClaimResponse: UndoClaimResponse;
  DeclineOfferRequest: DeclineOfferRequest;
  DeclineOfferResponse: DeclineOfferResponse;
  ReportAbsenceRequest: ReportAbsenceRequest;
  ReportAbsenceResponse: ReportAbsenceResponse;
  WithdrawAbsenceRequest: WithdrawAbsenceRequest;
  WithdrawAbsenceResponse: WithdrawAbsenceResponse;
  RunMatchingNowRequest: RunMatchingNowRequest;
  RunMatchingNowResponse: RunMatchingNowResponse;
  LinkAccountRequest: LinkAccountRequest;
  LinkAccountResponse: LinkAccountResponse;
  RegisterPushTokenRequest: RegisterPushTokenRequest;
  RegisterPushTokenResponse: RegisterPushTokenResponse;
  AssignManuallyRequest: AssignManuallyRequest;
  AssignManuallyResponse: AssignManuallyResponse;
  SendNewWaveRequest: SendNewWaveRequest;
  SendNewWaveResponse: SendNewWaveResponse;
  ResolveEscalationRequest: ResolveEscalationRequest;
  ResolveEscalationResponse: ResolveEscalationResponse;
  MarkOfferOpenedRequest: MarkOfferOpenedRequest;
  MarkOfferOpenedResponse: MarkOfferOpenedResponse;
  UpdatePreferencesRequest: UpdatePreferencesRequest;
  UpdatePreferencesResponse: UpdatePreferencesResponse;
  SetUnavailableRequest: SetUnavailableRequest;
  SetUnavailableResponse: SetUnavailableResponse;
  RemoveUnavailableRequest: RemoveUnavailableRequest;
  RemoveUnavailableResponse: RemoveUnavailableResponse;
  MyDataRequest: MyDataRequest;
  MyDataResponse: MyDataResponse;
  MyDataShift: MyDataShift;
  UpdateSchoolConfigRequest: UpdateSchoolConfigRequest;
  UpdateSchoolConfigResponse: UpdateSchoolConfigResponse;
  CreateAbsenceRequest: CreateAbsenceRequest;
  CreateAbsenceResponse: CreateAbsenceResponse;
  UpsertSubstituteRequest: UpsertSubstituteRequest;
  UpsertSubstituteResponse: UpsertSubstituteResponse;
  SetSubstituteStatusRequest: SetSubstituteStatusRequest;
  SetSubstituteStatusResponse: SetSubstituteStatusResponse;
  SubstituteFiguresRequest: SubstituteFiguresRequest;
  SubstituteFiguresResponse: SubstituteFiguresResponse;
  CloseAdminTaskRequest: CloseAdminTaskRequest;
  CloseAdminTaskResponse: CloseAdminTaskResponse;
}

export type CallableDefinition = keyof CallableTypes;

export type ValidationResult<T> = { ok: true; value: T } | { ok: false; errors: string[] };

const ajv = new Ajv2020({ strict: true, allErrors: true });
addFormats(ajv);
for (const schema of schemas) {
  ajv.addSchema(schema);
}

const BASE = "https://schema.innhopp.no";

function formatError(error: ErrorObject): string {
  return `${error.instancePath || "/"} ${error.message ?? "is invalid"}`;
}

function check<T>(id: string, data: unknown): ValidationResult<T> {
  const validator = ajv.getSchema<T>(id);
  if (!validator) {
    throw new Error(`No schema registered for ${id}`);
  }
  if (validator(data)) {
    // ajv has checked the shape, so the cast is safe.
    return { ok: true, value: data as T };
  }
  return { ok: false, errors: (validator.errors ?? []).map(formatError) };
}

/** Validates a document against the schema of its collection. */
export function validate<K extends SchemaName>(
  name: K,
  data: unknown,
): ValidationResult<SchemaTypes[K]> {
  return check<SchemaTypes[K]>(`${BASE}/${name}.schema.json`, data);
}

/** Validates a callable request or response against callables.json. */
export function validateCallable<K extends CallableDefinition>(
  name: K,
  data: unknown,
): ValidationResult<CallableTypes[K]> {
  return check<CallableTypes[K]>(`${BASE}/callables.json#/$defs/${name}`, data);
}

/**
 * Validates the custom claims of a Firebase Auth user against AuthClaims in
 * common.schema.json (decisions/0009). Pass only the custom keys, not the
 * whole token, because the token also holds standard keys like iat and sub.
 */
export function validateAuthClaims(data: unknown): ValidationResult<AuthClaims> {
  return check<AuthClaims>(`${BASE}/common.schema.json#/$defs/AuthClaims`, data);
}
