import { androidAssociation } from '@/shared/lib/mobile-association';
export const dynamic = 'force-dynamic';
export function GET() {
  return Response.json(androidAssociation(), { headers: { 'Cache-Control': 'public, max-age=300, must-revalidate' } });
}
