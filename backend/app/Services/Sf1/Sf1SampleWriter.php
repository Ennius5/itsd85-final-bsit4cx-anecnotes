<?php

namespace App\Services\Sf1;

use Carbon\CarbonImmutable;
use PhpOffice\PhpSpreadsheet\Shared\Date as ExcelDate;
use PhpOffice\PhpSpreadsheet\Spreadsheet;
use PhpOffice\PhpSpreadsheet\Writer\Xlsx;

/**
 * Writes a synthetic SF1 in the LIS layout, for tests and the demo (RA 10173:
 * no real learner data). LRNs start with 9999 so they are clearly fake.
 */
class Sf1SampleWriter
{
    private const LAST = ['Dela Cruz', 'Santos', 'Reyes', 'Garcia', 'Mendoza', 'Bautista', 'Villanueva', 'Ramos', 'Aquino', 'Castillo', 'Flores', 'Navarro', 'Torres', 'Domingo', 'Salazar', 'Pascual', 'Manalo', 'Soriano', 'Valdez', 'Lopez'];

    private const MALE = ['Juan', 'Jose', 'Miguel', 'Paolo', 'Carlo', 'Mark', 'John Paul', 'Christian', 'Rafael', 'Gabriel', 'Joshua', 'Kenneth'];

    private const FEMALE = ['Maria', 'Ana', 'Angelica', 'Kristine', 'Joy', 'Camille', 'Patricia', 'Bea', 'Nicole', 'Jasmine', 'Princess', 'Andrea'];

    /** Middle names are mothers' surnames in the Philippines. */
    private const MIDDLE = ['Cruz', 'Ramos', 'Gomez', 'Rivera', 'Diaz', 'Morales', 'Perez', 'Castro', 'Lim', 'Tan'];

    public function write(string $path, int $gradeLevel = 8, string $section = 'Sampaguita', string $schoolYear = '2026-2027', int $males = 20, int $females = 20, int $seed = 1): void
    {
        mt_srand($seed);
        $book = new Spreadsheet;
        $sheet = $book->getActiveSheet()->setTitle('SF1');

        $sheet->setCellValue('A1', 'School Form 1 (SF 1) School Register');
        $sheet->fromArray(['School ID', '309999', null, 'Region', 'X', null, 'Division', 'Demo Division'], null, 'A3');
        $sheet->fromArray(['School Name', 'Day Village National High School', null, 'School Year', $schoolYear, null, 'Grade Level', "Grade {$gradeLevel}", 'Section', $section], null, 'A4');
        $sheet->fromArray([
            'LRN', 'NAME (Last Name, First Name, Name Extension, Middle Name)', 'Sex (M/F)', 'BIRTH DATE (mm/dd/yyyy)',
            'AGE as of 1st Friday of June', 'MOTHER TONGUE', 'RELIGION',
            "Father's Name (Last Name, First Name, Middle Name)", "Mother's Maiden Name (Last Name, First Name, Middle Name)",
        ], null, 'A6');

        $row = 7;
        $n = 1;
        $born = CarbonImmutable::create((int) substr($schoolYear, 0, 4) - 6 - $gradeLevel, 1, 1);
        foreach (['M' => [$males, self::MALE], 'F' => [$females, self::FEMALE]] as $sex => [$count, $firstNames]) {
            for ($i = 0; $i < $count; $i++, $row++, $n++) {
                $last = self::LAST[mt_rand(0, count(self::LAST) - 1)];
                $name = mb_strtoupper($last.', '.$firstNames[mt_rand(0, count($firstNames) - 1)].', , '.self::MIDDLE[mt_rand(0, count(self::MIDDLE) - 1)]);
                $sheet->setCellValueExplicit("A{$row}", sprintf('9999%08d', $seed * 1000 + $n), 's');
                $sheet->setCellValue("B{$row}", $name);
                $sheet->setCellValue("C{$row}", $sex);
                $sheet->setCellValue("D{$row}", ExcelDate::PHPToExcel($born->addDays(mt_rand(0, 364))));
                $sheet->getStyle("D{$row}")->getNumberFormat()->setFormatCode('mm/dd/yyyy');
                $sheet->setCellValue("F{$row}", 'Cebuano');
            }
            $sheet->setCellValue("B{$row}", $sex === 'M' ? '<=== TOTAL MALE' : '<=== TOTAL FEMALE');
            $sheet->setCellValue("C{$row}", $count);
            $row++;
        }
        $sheet->setCellValue("B{$row}", '<=== COMBINED');
        $sheet->setCellValue("C{$row}", $males + $females);

        (new Xlsx($book))->save($path);
    }
}
