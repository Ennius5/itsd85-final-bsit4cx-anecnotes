<?php

namespace App\Services\Sf1;

/** What an SF1 file contains: the section header and the learner rows. */
class Sf1Result
{
    /** @var list<array{row: int, lrn: string, last_name: string, first_name: string, middle_name: ?string, sex: string, birthdate: string}> */
    public array $learners = [];

    /** @var list<array{row: int, message: string}> */
    public array $errors = [];

    public function __construct(
        public ?int $gradeLevel,
        public ?string $section,
        public ?string $schoolYear,
    ) {}
}
