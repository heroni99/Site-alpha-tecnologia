-- Operator supplies alpha.fixture_actor and alpha.fixture_tag within a transaction.
-- Run ONLY on the isolated homologation project after deleting its Storage objects.
do $$begin
 if not exists(select 1 from auth.users u join alpha_private.staff s on s.user_id=u.id
 where u.id=current_setting('alpha.fixture_actor')::uuid
 and u.email='business-'||current_setting('alpha.fixture_tag')||'@example.invalid'
 and s.display_name='Homologação Bloco 5 descartável') then raise exception 'Not an identified disposable fixture';end if;
end $$;
create temporary table fixture_orders on commit drop as select id from alpha_private.service_orders where received_by=current_setting('alpha.fixture_actor')::uuid;
create temporary table fixture_cases on commit drop as select id from alpha_private.crm_cases where created_by=current_setting('alpha.fixture_actor')::uuid or order_id in(select id from fixture_orders) or name='Lead HTTP fictício '||current_setting('alpha.fixture_tag');
delete from alpha_private.provider_events where case_id in(select id from fixture_cases);
delete from alpha_private.portal_contact_requests where case_id in(select id from fixture_cases);
delete from alpha_private.lead_submissions where case_id in(select id from fixture_cases);
delete from alpha_private.conversion_events where case_id in(select id from fixture_cases);
delete from alpha_private.communication_consents where case_id in(select id from fixture_cases);
delete from alpha_private.crm_events where case_id in(select id from fixture_cases);
delete from alpha_private.message_queue where case_id in(select id from fixture_cases);
delete from alpha_private.crm_cases where id in(select id from fixture_cases);
delete from alpha_private.finance_payments where actor=current_setting('alpha.fixture_actor')::uuid;
delete from alpha_private.finance_accounts where invoice_id in(select id from alpha_private.invoices where actor=current_setting('alpha.fixture_actor')::uuid);
delete from alpha_private.invoices where actor=current_setting('alpha.fixture_actor')::uuid;
delete from alpha_private.cash_sessions where opened_by=current_setting('alpha.fixture_actor')::uuid;
delete from alpha_private.finance_categories where name='Receita fictícia '||current_setting('alpha.fixture_tag');
delete from alpha_private.business_entities where name='Entidade fictícia '||current_setting('alpha.fixture_tag');
delete from alpha_private.stock_movements where actor=current_setting('alpha.fixture_actor')::uuid;
delete from alpha_private.stock_items where sku='HTTP-'||current_setting('alpha.fixture_tag');
delete from alpha_private.suppliers where name='Fornecedor fictício '||current_setting('alpha.fixture_tag');
delete from alpha_private.quote_warranty_policies where quote_id in(select id from alpha_private.quotes where order_id in(select id from fixture_orders));
delete from alpha_private.quote_items where quote_id in(select id from alpha_private.quotes where order_id in(select id from fixture_orders));
delete from alpha_private.quotes where order_id in(select id from fixture_orders);
delete from alpha_private.order_documents where order_id in(select id from fixture_orders);
delete from alpha_private.order_receipts where order_id in(select id from fixture_orders);
delete from alpha_private.tracking_photos where order_id in(select id from fixture_orders);
delete from alpha_private.order_photos where order_id in(select id from fixture_orders);
delete from alpha_private.order_tracking where order_id in(select id from fixture_orders);
delete from alpha_private.order_checklists where order_id in(select id from fixture_orders);
delete from alpha_private.order_events where order_id in(select id from fixture_orders);
delete from alpha_private.service_orders where id in(select id from fixture_orders);
delete from alpha_private.device_field_values where device_id in(select id from alpha_private.devices where created_by=current_setting('alpha.fixture_actor')::uuid);
delete from alpha_private.devices where created_by=current_setting('alpha.fixture_actor')::uuid;
delete from alpha_private.customer_audit where customer_id in(select id from alpha_private.customers where created_by=current_setting('alpha.fixture_actor')::uuid);
delete from alpha_private.customers where created_by=current_setting('alpha.fixture_actor')::uuid;
delete from alpha_private.business_audit where actor=current_setting('alpha.fixture_actor')::uuid;
delete from alpha_private.business_requests where actor=current_setting('alpha.fixture_actor')::uuid;
delete from alpha_private.staff where user_id=current_setting('alpha.fixture_actor')::uuid;
