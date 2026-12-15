import { BadRequestException, Injectable, ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { ProtoEnvironment } from '../config/environment';

export type VisionItem = { name: string; ingredients: string[]; grams: number | null; confidence: number | null };
export type NutrientValues = { kcal: number | null; protein: number | null;
  carbs: number | null; fat: number | null; fibre: number | null };
export type RecognizedItem = VisionItem & { source: string; per100: NutrientValues };

export interface VisionProvider { identify(image: Buffer, mimeType: string): Promise<VisionItem[]> }
export interface CompositionProvider { match(name: string): Promise<{source: string; per100: NutrientValues} | null> }

export function validateImage(imageBase64: unknown, mimeType: unknown): {bytes: Buffer; mime: string} {
  if (typeof imageBase64 !== 'string' || !/^[A-Za-z0-9+/]+={0,2}$/.test(imageBase64) ||
      imageBase64.length > 2_800_000) throw new BadRequestException('Invalid image payload.');
  if (!['image/jpeg', 'image/png', 'image/webp'].includes(String(mimeType))) {
    throw new BadRequestException('Use JPEG, PNG or WebP.');
  }
  const bytes = Buffer.from(imageBase64, 'base64');
  if (bytes.length === 0 || bytes.length > 2 * 1024 * 1024) throw new BadRequestException('Image must be below 2 MB.');
  const jpeg = bytes.length > 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff;
  const png = bytes.length > 8 && bytes.subarray(0, 4).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47]));
  const webp = bytes.length > 12 && bytes.toString('ascii', 0, 4) === 'RIFF' && bytes.toString('ascii', 8, 12) === 'WEBP';
  if ((mimeType === 'image/jpeg' && !jpeg) || (mimeType === 'image/png' && !png) ||
      (mimeType === 'image/webp' && !webp)) throw new BadRequestException('Image type does not match its content.');
  return {bytes, mime: mimeType as string};
}

const visionSchema = {type: 'object', additionalProperties: false, required: ['items'],
  properties: {items: {type: 'array', items: {type: 'object', additionalProperties: false,
    required: ['name', 'ingredients', 'grams', 'confidence'], properties: {
      name: {type: 'string'}, ingredients: {type: 'array', items: {type: 'string'}},
      grams: {type: ['number', 'null']}, confidence: {type: ['number', 'null']},
    }}}}};

@Injectable()
export class OpenAiVisionProvider implements VisionProvider {
  constructor(private readonly config: ConfigService<ProtoEnvironment, true>) {}
  async identify(image: Buffer, mimeType: string): Promise<VisionItem[]> {
    const key = this.config.get('OPENAI_API_KEY', {infer: true});
    const model = this.config.get('OPENAI_VISION_MODEL', {infer: true});
    if (!key || !model) throw new ServiceUnavailableException('AI provider is not configured.');
    let response: Response;
    try {
      response = await fetch('https://api.openai.com/v1/responses', {
        method: 'POST', signal: AbortSignal.timeout(30000),
        headers: {'Authorization': `Bearer ${key}`, 'Content-Type': 'application/json'},
        body: JSON.stringify({model, store: false, max_output_tokens: 1200,
          input: [{role: 'user', content: [
            {type: 'input_text', text: 'Identify up to 8 visible foods separately. List only possible ingredients visible or strongly implied; never claim exact hidden ingredients. Estimate grams only if reasonably possible, otherwise null. Confidence is 0 to 1, or null if uncertain. Do not estimate nutrients. Return an empty list if no food is identifiable.'},
            {type: 'input_image', image_url: `data:${mimeType};base64,${image.toString('base64')}`, detail: 'low'},
          ]}], text: {format: {type: 'json_schema', name: 'food_candidates',
            strict: true, schema: visionSchema}}}),
      });
    } catch { throw new ServiceUnavailableException('AI provider is unavailable.'); }
    if (!response.ok) throw new ServiceUnavailableException('AI provider rejected the request.');
    const body = await response.json() as Record<string, unknown>;
    const output = body.output;
    if (!Array.isArray(output)) throw new ServiceUnavailableException('AI response was incomplete.');
    const text = output.flatMap((entry: Record<string, unknown>) =>
      Array.isArray(entry.content) ? entry.content : [])
      .filter((entry: Record<string, unknown>) => entry.type === 'output_text')
      .map((entry: Record<string, unknown>) => entry.text).join('');
    let parsed: unknown;
    try { parsed = JSON.parse(text); } catch { throw new ServiceUnavailableException('AI response was invalid.'); }
    return parseVisionItems(parsed);
  }
}

export function parseVisionItems(value: unknown): VisionItem[] {
  if (!value || typeof value !== 'object' || !('items' in value) ||
      !Array.isArray(value.items) || value.items.length > 8) {
    throw new ServiceUnavailableException('AI response was invalid.');
  }
  return value.items.map((raw: unknown) => {
    if (!raw || typeof raw !== 'object') throw new ServiceUnavailableException('AI item was invalid.');
    const item = raw as Record<string, unknown>;
    const name = typeof item.name === 'string' ? item.name.trim() : '';
    const grams = item.grams;
    const confidence = item.confidence;
    if (!name || name.length > 120 || !Array.isArray(item.ingredients) ||
        item.ingredients.length > 12 || item.ingredients.some((v: unknown) => typeof v !== 'string') ||
        (grams !== null && (typeof grams !== 'number' || !Number.isFinite(grams) || grams <= 0 || grams > 2000)) ||
        (confidence !== null && (typeof confidence !== 'number' || !Number.isFinite(confidence) || confidence < 0 || confidence > 1))) {
      throw new ServiceUnavailableException('AI item was invalid.');
    }
    return {name, ingredients: item.ingredients as string[], grams: grams as number | null,
      confidence: confidence as number | null};
  });
}

@Injectable()
export class UsdaCompositionProvider implements CompositionProvider {
  constructor(private readonly config: ConfigService<ProtoEnvironment, true>) {}
  async match(name: string): Promise<{source: string; per100: NutrientValues} | null> {
    const key = this.config.get('USDA_FDC_API_KEY', {infer: true});
    if (!key) return null;
    const url = new URL('https://api.nal.usda.gov/fdc/v1/foods/search');
    url.searchParams.set('api_key', key);
    url.searchParams.set('query', name);
    url.searchParams.set('pageSize', '10');
    let response: Response;
    try { response = await fetch(url, {signal: AbortSignal.timeout(10000)}); }
    catch { return null; }
    if (!response.ok) return null;
    const body = await response.json() as {foods?: unknown[]};
    if (!Array.isArray(body.foods)) return null;
    const normalized = name.toLowerCase().trim();
    const candidate = body.foods.find((value): value is Record<string, unknown> => {
      if (!value || typeof value !== 'object') return false;
      const food = value as Record<string, unknown>;
      const description = String(food.description ?? '').toLowerCase().trim();
      return (description === normalized || description.startsWith(`${normalized},`)) &&
        ['Foundation', 'SR Legacy', 'Survey (FNDDS)'].includes(String(food.dataType));
    });
    if (!candidate || !Array.isArray(candidate.foodNutrients)) return null;
    const nutrients = candidate.foodNutrients as Record<string, unknown>[];
    const at = (ids: number[]): number | null => {
      const entry = nutrients.find((value) => ids.includes(Number(value.nutrientId)));
      const amount = entry?.value;
      return typeof amount === 'number' && Number.isFinite(amount) && amount >= 0 ? amount : null;
    };
    const per100 = {kcal: at([1008, 2047, 2048]), protein: at([1003]),
      carbs: at([1005]), fat: at([1004]), fibre: at([1079])};
    if (Object.values(per100).every((v) => v === null)) return null;
    return {source: `USDA FoodData Central ${candidate.fdcId ?? ''} (${candidate.dataType})`, per100};
  }
}

@Injectable()
export class RecognitionService {
  constructor(private readonly vision: OpenAiVisionProvider,
    private readonly composition: UsdaCompositionProvider) {}
  async recognize(image: Buffer, mimeType: string): Promise<RecognizedItem[]> {
    const candidates = await this.vision.identify(image, mimeType);
    return Promise.all(candidates.map(async (item) => {
      const match = await this.composition.match(item.name);
      return {...item, source: match?.source ?? 'No reliable food composition match',
        per100: match?.per100 ?? {kcal: null, protein: null, carbs: null, fat: null, fibre: null}};
    }));
  }
}
