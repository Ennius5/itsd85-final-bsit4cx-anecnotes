<?php

namespace App\Services\Sf1;

use Carbon\CarbonImmutable;
use PhpOffice\PhpSpreadsheet\Cell\Coordinate;
use PhpOffice\PhpSpreadsheet\IOFactory;
use PhpOffice\PhpSpreadsheet\Shared\Date as ExcelDate;
use PhpOffice\PhpSpreadsheet\Worksheet\Worksheet;
use Throwable;

/**
 * Reads a DepEd SF1 (School Register) workbook.
 *
 * Layouts differ between schools and LIS versions, so columns are found by their
 * header text, not by fixed positions. The name may be one cell ("DELA CRUZ, JUAN,
 * , SANTOS" as LIS exports it) or separate last / first / middle columns. Section,
 * grade level and school year come from the labelled cells above the table.
 */
class Sf1Parser
{
    /** Rows scanned for the table header. */
    private const HEADER_SCAN_ROWS = 40;

    /** @throws Sf1Exception when the file is not a readable SF1 */
    public function parse(string $path): Sf1Result
    {
        try {
            $reader = IOFactory::createReaderForFile($path);
            $reader->setReadDataOnly(true);
            $sheet = $reader->load($path)->getSheet(0);
        } catch (Throwable) {
            throw new Sf1Exception('The file could not be read as an Excel workbook.');
        }

        $headerRow = $this->findHeaderRow($sheet);
        $columns = $this->mapColumns($sheet, $headerRow);
        $meta = $this->readMeta($sheet, $headerRow);

        $result = new Sf1Result($meta['grade_level'], $meta['section'], $meta['school_year']);
        $seen = [];
        $lastRow = $sheet->getHighestDataRow();

        for ($row = $headerRow + 1; $row <= $lastRow; $row++) {
            $lrn = $this->lrn($sheet, $columns['lrn'], $row);
            $name = $this->name($sheet, $columns, $row);
            $rowText = mb_strtolower($lrn.' '.implode(' ', array_filter($name)));

            // Blank lines, sub-headers and the TOTAL MALE / TOTAL FEMALE lines (none has a numeric LRN).
            if (($lrn === '' && ($name['last_name'] ?? '') === '')
                || (! preg_match('/\d/', $lrn) && preg_match('/\b(total|name|male|female|combined)\b/', $rowText))) {
                continue;
            }

            if (! preg_match('/^\d{12}$/', $lrn)) {
                $result->errors[] = ['row' => $row, 'message' => 'LRN must be 12 digits.'];

                continue;
            }
            if (isset($seen[$lrn])) {
                $result->errors[] = ['row' => $row, 'message' => "LRN {$lrn} appears twice (also on row {$seen[$lrn]})."];

                continue;
            }
            if (($name['last_name'] ?? '') === '' || ($name['first_name'] ?? '') === '') {
                $result->errors[] = ['row' => $row, 'message' => 'Last and first name are required.'];

                continue;
            }

            $sex = $this->sex($this->text($sheet, $columns['sex'], $row));
            if ($sex === null) {
                $result->errors[] = ['row' => $row, 'message' => 'Sex must be M or F.'];

                continue;
            }

            $birthdate = $this->date($sheet->getCell([$columns['birthdate'], $row])->getValue());
            if ($birthdate === null) {
                $result->errors[] = ['row' => $row, 'message' => 'Birth date is missing or not a date.'];

                continue;
            }

            $seen[$lrn] = $row;
            $result->learners[] = [
                'row' => $row,
                'lrn' => $lrn,
                'last_name' => $name['last_name'],
                'first_name' => $name['first_name'],
                'middle_name' => $name['middle_name'] ?: null,
                'sex' => $sex,
                'birthdate' => $birthdate,
            ];
        }

        if ($result->learners === [] && $result->errors === []) {
            throw new Sf1Exception('No learners were found below the LRN header.');
        }

        return $result;
    }

    private function findHeaderRow(Worksheet $sheet): int
    {
        $maxCol = Coordinate::columnIndexFromString($sheet->getHighestDataColumn());
        for ($row = 1; $row <= self::HEADER_SCAN_ROWS; $row++) {
            for ($col = 1; $col <= $maxCol; $col++) {
                if (preg_match('/^\s*lrn\b/i', $this->text($sheet, $col, $row))) {
                    return $row;
                }
            }
        }

        throw new Sf1Exception('This does not look like an SF1: no "LRN" column header was found.');
    }

    /**
     * Header text may span the header row and the two rows below it (e.g. "NAME" with
     * "Last Name" / "First Name" underneath), so the three are read together.
     *
     * @return array{lrn: int, sex: int, birthdate: int, combined?: int, last?: int, first?: int, middle?: int}
     */
    private function mapColumns(Worksheet $sheet, int $headerRow): array
    {
        $maxCol = Coordinate::columnIndexFromString($sheet->getHighestDataColumn());
        $map = [];

        for ($col = 1; $col <= $maxCol; $col++) {
            $own = mb_strtolower($this->text($sheet, $col, $headerRow));
            $below = mb_strtolower($this->text($sheet, $col, $headerRow + 1).' '.$this->text($sheet, $col, $headerRow + 2));
            $text = trim($own.' '.$below);
            // Parents' and guardian's names, birthplace and address are not learner fields.
            if ($text === '' || preg_match('/father|mother|guardian|parent|place|address/', $text)) {
                continue;
            }

            $hasLast = str_contains($text, 'last name') || str_contains($text, 'surname');
            $hasFirst = str_contains($text, 'first name') || str_contains($text, 'given name');

            match (true) {
                ! isset($map['lrn']) && (bool) preg_match('/^\s*lrn\b/', $own) => $map['lrn'] = $col,
                ! isset($map['sex']) && (bool) preg_match('/\b(sex|gender)\b/', $text) => $map['sex'] = $col,
                ! isset($map['birthdate']) && str_contains($text, 'birth') => $map['birthdate'] = $col,
                $hasLast && $hasFirst && ! isset($map['combined']) => $map['combined'] = $col,
                $hasLast && ! isset($map['last']) => $map['last'] = $col,
                $hasFirst && ! isset($map['first']) => $map['first'] = $col,
                str_contains($text, 'middle') && ! isset($map['middle']) => $map['middle'] = $col,
                default => null,
            };
        }

        // "NAME" alone, with no hint of the parts, is treated as one combined cell.
        if (! isset($map['combined']) && ! isset($map['last'])) {
            for ($col = 1; $col <= $maxCol; $col++) {
                if (preg_match('/\bname\b/i', $this->text($sheet, $col, $headerRow))) {
                    $map['combined'] = $col;
                    break;
                }
            }
        }

        $missing = array_diff(['lrn', 'sex', 'birthdate'], array_keys($map));
        if (! isset($map['combined']) && ! (isset($map['last']) && isset($map['first']))) {
            $missing[] = 'name';
        }
        if ($missing !== [] || ! isset($map['lrn'], $map['sex'], $map['birthdate'])) {
            throw new Sf1Exception('Missing SF1 column(s): '.implode(', ', $missing).'.');
        }

        return $map;
    }

    /** @return array{grade_level: ?int, section: ?string, school_year: ?string} */
    private function readMeta(Worksheet $sheet, int $headerRow): array
    {
        $meta = ['grade_level' => null, 'section' => null, 'school_year' => null];
        $maxCol = Coordinate::columnIndexFromString($sheet->getHighestDataColumn());

        for ($row = 1; $row < $headerRow; $row++) {
            for ($col = 1; $col <= $maxCol; $col++) {
                $label = $this->text($sheet, $col, $row);
                $key = match (true) {
                    (bool) preg_match('/^grade\s*level\b/i', $label) => 'grade_level',
                    (bool) preg_match('/^section\b/i', $label) => 'section',
                    (bool) preg_match('/^school\s*year\b/i', $label) => 'school_year',
                    default => null,
                };
                if ($key === null || $meta[$key] !== null) {
                    continue;
                }

                // "Section: Rizal" in one cell, or the value in the next filled cell.
                $value = trim((string) preg_replace('/^[^:]*:/', '', $label));
                if ($value === '' || ! str_contains($label, ':')) {
                    $value = '';
                    for ($c = $col + 1; $c <= $maxCol && $value === ''; $c++) {
                        $value = $this->text($sheet, $c, $row);
                    }
                }
                if ($value === '') {
                    continue;
                }

                $meta[$key] = match ($key) {
                    'grade_level' => preg_match('/\d+/', $value, $m) ? (int) $m[0] : null,
                    'school_year' => preg_match('/(\d{4})\s*-\s*(\d{4})/', $value, $m) ? "{$m[1]}-{$m[2]}" : null,
                    default => mb_substr($value, 0, 60),
                };
            }
        }

        return $meta;
    }

    /**
     * @param  array<string, int>  $columns
     * @return array{last_name?: string, first_name?: string, middle_name?: string}
     */
    private function name(Worksheet $sheet, array $columns, int $row): array
    {
        if (isset($columns['combined'])) {
            $raw = $this->text($sheet, $columns['combined'], $row);
            if ($raw === '') {
                return [];
            }
            // LIS: "LAST, FIRST, EXTENSION, MIDDLE"; hand-made: "LAST, FIRST MIDDLE".
            $parts = array_map('trim', explode(',', $raw));
            $last = $parts[0];
            $first = $parts[1] ?? '';
            $middle = '';
            if (count($parts) >= 4) {
                $first = trim($first.' '.$parts[2]); // keep the name extension (Jr., III) with the first name
                $middle = $parts[3];
            } elseif (count($parts) === 3) {
                $middle = $parts[2];
            }

            return ['last_name' => $this->clean($last), 'first_name' => $this->clean($first), 'middle_name' => $this->clean($middle)];
        }

        return [
            'last_name' => $this->clean($this->text($sheet, $columns['last'] ?? 0, $row)),
            'first_name' => $this->clean($this->text($sheet, $columns['first'] ?? 0, $row)),
            'middle_name' => $this->clean($this->text($sheet, $columns['middle'] ?? 0, $row)),
        ];
    }

    private function lrn(Worksheet $sheet, int $col, int $row): string
    {
        $value = $sheet->getCell([$col, $row])->getValue();
        if (is_float($value) || is_int($value)) {
            return sprintf('%.0f', $value); // LRNs typed as numbers
        }

        return (string) preg_replace('/\s+/', '', (string) $value);
    }

    private function sex(string $value): ?string
    {
        return match (mb_strtoupper(mb_substr(trim($value), 0, 1))) {
            'M' => 'M',
            'F' => 'F',
            default => null,
        };
    }

    private function date(mixed $value): ?string
    {
        if (is_numeric($value) && (float) $value > 0) {
            return CarbonImmutable::instance(ExcelDate::excelToDateTimeObject((float) $value))->toDateString();
        }
        $value = trim((string) $value);
        foreach (['m/d/Y', 'n/j/Y', 'Y-m-d', 'm-d-Y', 'd-M-y', 'F j, Y', 'M j, Y'] as $format) {
            try {
                $date = CarbonImmutable::createFromFormat('!'.$format, $value);
            } catch (Throwable) {
                continue;
            }
            if ($date !== null && $date->format($format) === $value) {
                return $date->toDateString();
            }
        }

        return null;
    }

    /** Title-case an all-caps name ("DELA CRUZ" -> "Dela Cruz"); leave mixed case alone. */
    private function clean(string $value): string
    {
        $value = trim((string) preg_replace('/\s+/', ' ', $value));
        if ($value !== '' && $value === mb_strtoupper($value)) {
            $value = mb_convert_case(mb_strtolower($value), MB_CASE_TITLE);
        }

        return mb_substr($value, 0, 80);
    }

    private function text(Worksheet $sheet, int $col, int $row): string
    {
        if ($col < 1) {
            return '';
        }

        return trim((string) $sheet->getCell([$col, $row])->getValue());
    }
}
