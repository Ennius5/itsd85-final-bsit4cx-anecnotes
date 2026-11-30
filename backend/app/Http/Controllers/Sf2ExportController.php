<?php

namespace App\Http\Controllers;

use App\Models\AuditLog;
use App\Models\Section;
use App\Models\User;
use App\Services\Sf2\Sf2Writer;
use Carbon\CarbonImmutable;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\URL;
use Symfony\Component\HttpFoundation\BinaryFileResponse;

class Sf2ExportController extends Controller
{
    /** How long a download link from link() works. */
    private const LINK_MINUTES = 5;

    /**
     * Export SF2 attendance for one month.
     *
     * Roles: admin or the section's adviser. Returns the .xlsx.
     */
    public function export(Request $request, Section $section, Sf2Writer $writer): BinaryFileResponse
    {
        $this->authorizeExport($request->user(), $section);

        return $this->download($section, $this->month($request), $writer, $request->user());
    }

    /**
     * Get a short-lived download link for the SF2.
     *
     * Roles: admin or the section's adviser. The link works without a token for 5 minutes, so the app can open it in
     * the browser on web and Android.
     */
    public function link(Request $request, Section $section): JsonResponse
    {
        $user = $request->user();
        $this->authorizeExport($user, $section);
        $month = $this->month($request);

        $url = URL::temporarySignedRoute('sf2.download', now()->addMinutes(self::LINK_MINUTES), [
            'section' => $section->id,
            'month' => $month->format('Y-m'),
            'user' => $user?->id,
        ], absolute: false); // relative: valid behind the tunnel and on the LAN address alike

        return response()->json(['url' => $url, 'expires_at' => now()->addMinutes(self::LINK_MINUTES)->toIso8601String()]);
    }

    /** The signed download (no token; the signature proves who asked). */
    public function signedDownload(Request $request, Section $section, Sf2Writer $writer): BinaryFileResponse
    {
        $user = User::find($request->integer('user'));
        $this->authorizeExport($user, $section);

        return $this->download($section, $this->month($request), $writer, $user);
    }

    private function download(Section $section, CarbonImmutable $month, Sf2Writer $writer, ?User $user): BinaryFileResponse
    {
        $path = $writer->write($section, $month);
        AuditLog::record('sf2_exported', $section, null, ['month' => $month->format('Y-m')], $user?->id);
        $name = sprintf('SF2_%s_%s.xlsx', preg_replace('/[^A-Za-z0-9-]+/', '-', $section->label()), $month->format('Y-m'));

        return response()->download($path, $name, [
            'Content-Type' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ])->deleteFileAfterSend();
    }

    private function month(Request $request): CarbonImmutable
    {
        $data = $request->validate(['month' => ['required', 'date_format:Y-m']]);

        return CarbonImmutable::createFromFormat('!Y-m', $data['month']);
    }

    private function authorizeExport(mixed $user, Section $section): void
    {
        abort_unless($user instanceof User && $user->is_active && ($user->isAdmin() || $section->adviser_id === $user->id), 403, 'Only the adviser or an admin can export SF2.');
    }
}
