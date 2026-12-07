export interface NqonParseOptions {
  source?: string;
}

export interface NqonStringifyOptions {
  compact?: boolean;
  indent?: number | string;
}

export interface NqonToJsonOptions extends NqonParseOptions {
  space?: number | string;
}

export type NqonValue =
  | string
  | number
  | boolean
  | null
  | NqonValue[]
  | { [key: string]: NqonValue };

export function parse(text: string, options?: NqonParseOptions): Record<string, NqonValue>;
export function parseValue(text: string, options?: NqonParseOptions): NqonValue;
export function stringify(value: Record<string, NqonValue>, options?: NqonStringifyOptions): string;
export function stringifyValue(value: NqonValue, options?: NqonStringifyOptions): string;
export function validate(text: string, options?: NqonParseOptions): boolean;
export function toJson(text: string, options?: NqonToJsonOptions): string;
export function fromJson(jsonText: string, options?: NqonStringifyOptions): string;
export function format(text: string, options?: NqonParseOptions & NqonStringifyOptions): string;
export function loadFileSync(path: string): Record<string, NqonValue>;
export function loadFile(path: string): Promise<Record<string, NqonValue>>;
export function saveFileSync(path: string, value: Record<string, NqonValue>, options?: NqonStringifyOptions): void;
export function saveFile(path: string, value: Record<string, NqonValue>, options?: NqonStringifyOptions): Promise<void>;
