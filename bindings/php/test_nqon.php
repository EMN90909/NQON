<?php
require __DIR__ . '/nqon.php';
$doc = Noqeri\Nqon\parse(file_get_contents(__DIR__ . '/../../examples/project-latest.nqon'));
assert($doc['name'] === 'demo');
assert($doc['version'] === '>');
assert($doc['private'] === true);
assert($doc['packages']['forge'] === '>');
assert($doc['platforms'][1] === 'windows');
echo "PHP_BINDINGS_OK\n";
