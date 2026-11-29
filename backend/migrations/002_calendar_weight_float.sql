-- Вес подхода стал дробным — итоговые тоннаж и максимум тоже
ALTER TABLE calendar ALTER COLUMN total_weight TYPE double precision;
ALTER TABLE calendar ALTER COLUMN max_weight TYPE double precision;
