<?php

namespace App\Services\Sf1;

use RuntimeException;

/** The uploaded file cannot be read as an SF1. The message is shown to the admin. */
class Sf1Exception extends RuntimeException {}
