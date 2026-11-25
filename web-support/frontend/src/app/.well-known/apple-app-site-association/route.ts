import { appleAssociation } from '@/shared/lib/mobile-association';
export const dynamic = 'force-dynamic';
export function GET() {
  return Response.json(appleAssociation(), { headers: { 'Cache-Control': 'public, max-age=300, must-revalidate' } });
}
