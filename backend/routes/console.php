<?php

use App\Services\Sf1\Sf1SampleWriter;
use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

Artisan::command('sf1:sample {path : Where to write the .xlsx} {--grade=8} {--section=Sampaguita} {--year=2026-2027} {--males=20} {--females=20} {--seed=1}', function (Sf1SampleWriter $writer) {
    $writer->write(
        (string) $this->argument('path'), (int) $this->option('grade'), (string) $this->option('section'),
        (string) $this->option('year'), (int) $this->option('males'), (int) $this->option('females'), (int) $this->option('seed'),
    );
    $this->info('Wrote a synthetic SF1 to '.$this->argument('path'));
})->purpose('Write a synthetic SF1 class list (fake learners) for testing the import');
