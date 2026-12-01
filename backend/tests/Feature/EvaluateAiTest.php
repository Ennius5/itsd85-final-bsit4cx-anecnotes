<?php

use App\Models\AiAnalysis;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\Http;

it('evaluates the classifier and the flag rule without saving anything, with names redacted', function () {
    fakeAiProviders();
    Http::fake(['main.test/*' => Http::response(aiReply(validClassification()))]); // always "aggression_bullying, medium"
    $dir = sys_get_temp_dir().'/anecnotes-eval-'.uniqid();
    mkdir($dir);
    file_put_contents("$dir/set.csv", "id,student_name,description,location,action_taken,category,severity\n"
        ."B1,Juan Dela Cruz,Juan pushed a classmate.,Hallway,,aggression_bullying,medium\n"
        ."T1,Maria Santos,Maria was late again.,,,attendance_tardiness,low\n");
    file_put_contents("$dir/tl.csv", "timeline,should_flag,why,days_ago,student_name,description\n"
        ."TL1,yes,three,20,Ana Cruz,Ana hit a classmate.\nTL1,yes,three,10,Ana Cruz,Ana hit a classmate again.\nTL1,yes,three,2,Ana Cruz,Ana hit him again.\n"
        ."TL2,no,old,90,Ben Uy,Ben was rude.\n");

    $this->artisan('ai:evaluate', ['testset' => "$dir/set.csv", '--timelines' => "$dir/tl.csv", '--out' => $dir, '--delay' => 0])
        ->assertSuccessful();

    $report = file_get_contents(glob("$dir/results-*.md")[0]);
    expect($report)->toContain('| Category accuracy | reported | 0.50')
        ->and($report)->toContain('| Flag precision | >= 0.80 | **1.00** | yes')
        ->and($report)->toContain('| Flag recall | >= 0.80 | **1.00** | yes')
        ->and(AiAnalysis::count())->toBe(0);
    Http::assertNotSent(fn (Request $r) => str_contains($r->body(), 'Juan') || str_contains($r->body(), 'Maria'));
});
