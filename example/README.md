# Examples

English · [한국어](README.ko.md)

One small file per AWS operation. All of them run offline, with Zig 0.17.1 and no AWS account.

- [Index](#index) of every example
- [Recipes](RECIPES.md): short guides for common tasks, with the IAM permissions they need
- [Three CLI applications](APPS.md): S3, SQS and DynamoDB apps with error recovery

## Run an example

From the repository root:

```sh
zig build example-s3-put-object
zig build example-dynamodb-get-item
zig build examples  # all of them
```

An offline run checks that the example builds and stops with `MissingCredentials` before any network access. Examples that only sign locally use dummy keys. This does not check AWS permissions or live responses.

The same commands work inside `example/`, where `zig build run` runs everything.

## Create an app

Turn any example into a standalone project. Pass its path from the index without the extension, and a new directory outside this repository. Python 3 is needed only for this step.

```sh
python3 example/new_app.py sqs/send_message ../sender
cd ../sender
zig build run
```

This prints usage and sends nothing. If you move the app, update the library path in its `build.zig.zon`.

To use an example in an existing project, copy the file and call its `run` function with a client and an arena allocator. Release the arena once you have used the response.

## Run against AWS

**Live requests can incur costs, change resources or delete data.** Review the inputs in `src/operation.zig` first. Many examples use placeholder names such as `jobs` or `Example`.

Set `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` in your shell, plus `AWS_SESSION_TOKEN` for temporary credentials, then pass `--live`:

```sh
AWS_REGION=us-east-1 zig build run -- --live
```

Some points to check before you do:

- `sqs/send_message` needs `sqs:GetQueueUrl` and `sqs:SendMessage`.
- `sqs/create_queue` can return an existing queue with the same attributes, and `sqs/delete_queue` also deletes its remaining messages. Confirm that the queue is yours.
- DynamoDB examples expect a string partition key named `pk`.
- `s3/put_object` and `s3/upload_file` upload the `build.zig` in the working directory.

[application](application/src/main.zig) is a complete app that looks up a queue's URL and visibility timeout. It needs `sqs:GetQueueUrl` and `sqs:GetQueueAttributes`:

```sh
(cd example/application && AWS_REGION=us-east-1 zig build run -- --live jobs)
```

## Index

To run an example, join its service and name with hyphens. `dynamodb/get_item` becomes `zig build example-dynamodb-get-item`.

| Service | Examples |
| --- | --- |
| accessanalyzer | [get_analyzer](accessanalyzer/get_analyzer.zig), [list_analyzers](accessanalyzer/list_analyzers.zig) |
| account | [get_account_information](account/get_account_information.zig), [get_region_opt_status](account/get_region_opt_status.zig), [list_regions](account/list_regions.zig) |
| acm | [add_tags_to_certificate](acm/add_tags_to_certificate.zig), [delete_certificate](acm/delete_certificate.zig), [describe_certificate](acm/describe_certificate.zig), [list_certificates](acm/list_certificates.zig), [list_tags_for_certificate](acm/list_tags_for_certificate.zig), [remove_tags_from_certificate](acm/remove_tags_from_certificate.zig), [request_certificate](acm/request_certificate.zig) |
| apigateway | [get_resources](apigateway/get_resources.zig), [get_rest_api](apigateway/get_rest_api.zig), [get_rest_apis](apigateway/get_rest_apis.zig) |
| apigatewayv2 | [get_api](apigatewayv2/get_api.zig), [get_apis](apigatewayv2/get_apis.zig), [get_integration](apigatewayv2/get_integration.zig), [get_integrations](apigatewayv2/get_integrations.zig), [get_routes](apigatewayv2/get_routes.zig), [get_stages](apigatewayv2/get_stages.zig) |
| appconfig | [list_applications](appconfig/list_applications.zig), [list_configuration_profiles](appconfig/list_configuration_profiles.zig), [list_environments](appconfig/list_environments.zig) |
| applicationautoscaling | [deregister_scalable_target](applicationautoscaling/deregister_scalable_target.zig), [describe_scalable_targets](applicationautoscaling/describe_scalable_targets.zig), [register_scalable_target](applicationautoscaling/register_scalable_target.zig) |
| appstream | [create_stack](appstream/create_stack.zig), [delete_stack](appstream/delete_stack.zig), [describe_stacks](appstream/describe_stacks.zig), [update_stack](appstream/update_stack.zig) |
| athena | [batch_get_named_query](athena/batch_get_named_query.zig), [create_named_query](athena/create_named_query.zig), [create_work_group](athena/create_work_group.zig), [delete_named_query](athena/delete_named_query.zig), [delete_work_group](athena/delete_work_group.zig), [get_named_query](athena/get_named_query.zig), [get_work_group](athena/get_work_group.zig), [list_named_queries](athena/list_named_queries.zig), [list_work_groups](athena/list_work_groups.zig), [update_named_query](athena/update_named_query.zig) |
| autoscaling | [describe_auto_scaling_groups](autoscaling/describe_auto_scaling_groups.zig), [describe_policies](autoscaling/describe_policies.zig), [describe_scaling_activities](autoscaling/describe_scaling_activities.zig), [describe_scheduled_actions](autoscaling/describe_scheduled_actions.zig) |
| autoscalingplans | [create_scaling_plan](autoscalingplans/create_scaling_plan.zig), [delete_scaling_plan](autoscalingplans/delete_scaling_plan.zig), [describe_scaling_plan_resources](autoscalingplans/describe_scaling_plan_resources.zig), [describe_scaling_plans](autoscalingplans/describe_scaling_plans.zig) |
| backup | [describe_backup_vault](backup/describe_backup_vault.zig), [list_backup_vaults](backup/list_backup_vaults.zig), [list_recovery_points_by_backup_vault](backup/list_recovery_points_by_backup_vault.zig) |
| batch | [describe_compute_environments](batch/describe_compute_environments.zig), [describe_job_definitions](batch/describe_job_definitions.zig), [describe_job_queues](batch/describe_job_queues.zig) |
| bcmdataexports | [get_table](bcmdataexports/get_table.zig), [list_tables](bcmdataexports/list_tables.zig) |
| bedrock | [converse](bedrock/converse.zig), [invoke_model](bedrock/invoke_model.zig) |
| budgets | [create_budget](budgets/create_budget.zig), [delete_budget](budgets/delete_budget.zig), [describe_budget](budgets/describe_budget.zig), [describe_budgets](budgets/describe_budgets.zig) |
| client | [json](client/json.zig), [json_at](client/json_at.zig), [pages](client/pages.zig), [request](client/request.zig), [retry_policy](client/retry_policy.zig), [timeouts](client/timeouts.zig) |
| cloudformation | [describe_stack_events](cloudformation/describe_stack_events.zig), [describe_stack_resource](cloudformation/describe_stack_resource.zig), [describe_stacks](cloudformation/describe_stacks.zig), [list_stack_resources](cloudformation/list_stack_resources.zig), [list_stacks](cloudformation/list_stacks.zig) |
| cloudfront | [get_cache_policy](cloudfront/get_cache_policy.zig), [get_distribution](cloudfront/get_distribution.zig), [get_invalidation](cloudfront/get_invalidation.zig), [list_cache_policies](cloudfront/list_cache_policies.zig), [list_distributions](cloudfront/list_distributions.zig), [list_invalidations](cloudfront/list_invalidations.zig) |
| cloudmap | [create_http_namespace](cloudmap/create_http_namespace.zig), [delete_namespace](cloudmap/delete_namespace.zig), [get_namespace](cloudmap/get_namespace.zig), [get_operation](cloudmap/get_operation.zig), [get_service](cloudmap/get_service.zig), [list_instances](cloudmap/list_instances.zig), [list_namespaces](cloudmap/list_namespaces.zig), [list_services](cloudmap/list_services.zig) |
| cloudtrail | [describe_trails](cloudtrail/describe_trails.zig), [get_event_selectors](cloudtrail/get_event_selectors.zig), [get_trail_status](cloudtrail/get_trail_status.zig), [list_trails](cloudtrail/list_trails.zig), [lookup_events](cloudtrail/lookup_events.zig) |
| cloudwatch | [delete_alarms](cloudwatch/delete_alarms.zig), [delete_dashboards](cloudwatch/delete_dashboards.zig), [describe_alarms](cloudwatch/describe_alarms.zig), [disable_alarm_actions](cloudwatch/disable_alarm_actions.zig), [enable_alarm_actions](cloudwatch/enable_alarm_actions.zig), [get_dashboard](cloudwatch/get_dashboard.zig), [list_dashboards](cloudwatch/list_dashboards.zig), [list_metrics](cloudwatch/list_metrics.zig), [put_dashboard](cloudwatch/put_dashboard.zig), [put_metric_alarm](cloudwatch/put_metric_alarm.zig), [put_metric_data](cloudwatch/put_metric_data.zig) |
| cloudwatchlogs | [create_log_group](cloudwatchlogs/create_log_group.zig), [create_log_stream](cloudwatchlogs/create_log_stream.zig), [delete_log_group](cloudwatchlogs/delete_log_group.zig), [delete_log_stream](cloudwatchlogs/delete_log_stream.zig), [delete_retention_policy](cloudwatchlogs/delete_retention_policy.zig), [describe_log_groups](cloudwatchlogs/describe_log_groups.zig), [describe_log_streams](cloudwatchlogs/describe_log_streams.zig), [describe_metric_filters](cloudwatchlogs/describe_metric_filters.zig), [describe_subscription_filters](cloudwatchlogs/describe_subscription_filters.zig), [filter_log_events](cloudwatchlogs/filter_log_events.zig), [get_log_events](cloudwatchlogs/get_log_events.zig), [put_log_events](cloudwatchlogs/put_log_events.zig), [put_retention_policy](cloudwatchlogs/put_retention_policy.zig), [test_metric_filter](cloudwatchlogs/test_metric_filter.zig) |
| codeartifact | [describe_repository](codeartifact/describe_repository.zig), [list_domains](codeartifact/list_domains.zig), [list_repositories_in_domain](codeartifact/list_repositories_in_domain.zig) |
| codebuild | [batch_get_builds](codebuild/batch_get_builds.zig), [batch_get_projects](codebuild/batch_get_projects.zig), [create_project](codebuild/create_project.zig), [delete_project](codebuild/delete_project.zig), [list_builds](codebuild/list_builds.zig), [list_builds_for_project](codebuild/list_builds_for_project.zig), [list_projects](codebuild/list_projects.zig), [start_build](codebuild/start_build.zig) |
| codecommit | [batch_get_repositories](codecommit/batch_get_repositories.zig), [create_repository](codecommit/create_repository.zig), [delete_repository](codecommit/delete_repository.zig), [get_branch](codecommit/get_branch.zig), [get_commit](codecommit/get_commit.zig), [get_repository](codecommit/get_repository.zig), [list_branches](codecommit/list_branches.zig), [list_repositories](codecommit/list_repositories.zig) |
| codeconnections | [create_connection](codeconnections/create_connection.zig), [delete_connection](codeconnections/delete_connection.zig), [get_connection](codeconnections/get_connection.zig), [list_connections](codeconnections/list_connections.zig) |
| codedeploy | [create_application](codedeploy/create_application.zig), [delete_application](codedeploy/delete_application.zig), [get_application](codedeploy/get_application.zig), [list_applications](codedeploy/list_applications.zig) |
| codepipeline | [create_custom_action_type](codepipeline/create_custom_action_type.zig), [delete_custom_action_type](codepipeline/delete_custom_action_type.zig), [list_action_types](codepipeline/list_action_types.zig), [list_pipelines](codepipeline/list_pipelines.zig) |
| cognito | [create_user_pool](cognito/create_user_pool.zig), [delete_user_pool](cognito/delete_user_pool.zig), [describe_user_pool](cognito/describe_user_pool.zig), [describe_user_pool_client](cognito/describe_user_pool_client.zig), [list_user_pool_clients](cognito/list_user_pool_clients.zig), [list_user_pools](cognito/list_user_pools.zig) |
| cognitoidentity | [create_identity_pool](cognitoidentity/create_identity_pool.zig), [delete_identity_pool](cognitoidentity/delete_identity_pool.zig), [describe_identity_pool](cognitoidentity/describe_identity_pool.zig), [list_identity_pools](cognitoidentity/list_identity_pools.zig) |
| comprehend | [detect_dominant_language](comprehend/detect_dominant_language.zig), [detect_entities](comprehend/detect_entities.zig), [detect_key_phrases](comprehend/detect_key_phrases.zig), [detect_sentiment](comprehend/detect_sentiment.zig) |
| computeoptimizer | [get_enrollment_status](computeoptimizer/get_enrollment_status.zig), [get_recommendation_summaries](computeoptimizer/get_recommendation_summaries.zig) |
| config | [delete_config_rule](config/delete_config_rule.zig), [describe_config_rules](config/describe_config_rules.zig), [describe_configuration_recorder_status](config/describe_configuration_recorder_status.zig), [describe_configuration_recorders](config/describe_configuration_recorders.zig), [describe_delivery_channels](config/describe_delivery_channels.zig), [put_config_rule](config/put_config_rule.zig) |
| costexplorer | [get_cost_and_usage](costexplorer/get_cost_and_usage.zig) |
| credentials | [cache](credentials/cache.zig), [container](credentials/container.zig), [imds](credentials/imds.zig), [provider](credentials/provider.zig), [role](credentials/role.zig), [shared_profile](credentials/shared_profile.zig), [sso](credentials/sso.zig) |
| datasync | [create_location_s3](datasync/create_location_s3.zig), [delete_location](datasync/delete_location.zig), [describe_location_s3](datasync/describe_location_s3.zig), [list_locations](datasync/list_locations.zig) |
| dax | [create_parameter_group](dax/create_parameter_group.zig), [delete_parameter_group](dax/delete_parameter_group.zig), [describe_parameter_groups](dax/describe_parameter_groups.zig), [describe_parameters](dax/describe_parameters.zig), [update_parameter_group](dax/update_parameter_group.zig) |
| directconnect | [create_direct_connect_gateway](directconnect/create_direct_connect_gateway.zig), [delete_direct_connect_gateway](directconnect/delete_direct_connect_gateway.zig), [describe_connections](directconnect/describe_connections.zig), [describe_direct_connect_gateways](directconnect/describe_direct_connect_gateways.zig), [describe_locations](directconnect/describe_locations.zig), [describe_virtual_interfaces](directconnect/describe_virtual_interfaces.zig) |
| directoryservice | [describe_directories](directoryservice/describe_directories.zig), [get_directory_limits](directoryservice/get_directory_limits.zig), [list_log_subscriptions](directoryservice/list_log_subscriptions.zig) |
| dms | [create_endpoint](dms/create_endpoint.zig), [delete_endpoint](dms/delete_endpoint.zig), [describe_endpoints](dms/describe_endpoints.zig), [describe_replication_instances](dms/describe_replication_instances.zig), [describe_replication_tasks](dms/describe_replication_tasks.zig) |
| dynamodb | [batch_get_item](dynamodb/batch_get_item.zig), [create_backup](dynamodb/create_backup.zig), [create_table](dynamodb/create_table.zig), [crud](dynamodb/crud.zig), [delete_item](dynamodb/delete_item.zig), [delete_table](dynamodb/delete_table.zig), [describe_backup](dynamodb/describe_backup.zig), [describe_continuous_backups](dynamodb/describe_continuous_backups.zig), [describe_table](dynamodb/describe_table.zig), [describe_time_to_live](dynamodb/describe_time_to_live.zig), [get_item](dynamodb/get_item.zig), [list_backups](dynamodb/list_backups.zig), [list_tables](dynamodb/list_tables.zig), [map_struct](dynamodb/map_struct.zig), [put_item](dynamodb/put_item.zig), [query](dynamodb/query.zig), [query_pages](dynamodb/query_pages.zig), [scan](dynamodb/scan.zig), [scan_pages](dynamodb/scan_pages.zig), [update_item](dynamodb/update_item.zig), [update_time_to_live](dynamodb/update_time_to_live.zig) |
| dynamodbstreams | [describe_stream](dynamodbstreams/describe_stream.zig), [get_records](dynamodbstreams/get_records.zig), [get_shard_iterator](dynamodbstreams/get_shard_iterator.zig), [list_streams](dynamodbstreams/list_streams.zig) |
| ec2 | [describe_availability_zones](ec2/describe_availability_zones.zig), [describe_instances](ec2/describe_instances.zig), [describe_internet_gateways](ec2/describe_internet_gateways.zig), [describe_regions](ec2/describe_regions.zig), [describe_route_tables](ec2/describe_route_tables.zig), [describe_security_groups](ec2/describe_security_groups.zig), [describe_subnets](ec2/describe_subnets.zig), [describe_vpcs](ec2/describe_vpcs.zig) |
| ecr | [create_repository](ecr/create_repository.zig), [delete_repository](ecr/delete_repository.zig), [describe_images](ecr/describe_images.zig), [describe_repositories](ecr/describe_repositories.zig), [get_registry_scanning_configuration](ecr/get_registry_scanning_configuration.zig), [list_images](ecr/list_images.zig), [list_tags_for_resource](ecr/list_tags_for_resource.zig), [tag_resource](ecr/tag_resource.zig), [untag_resource](ecr/untag_resource.zig) |
| ecrpublic | [create_repository](ecrpublic/create_repository.zig), [delete_repository](ecrpublic/delete_repository.zig), [describe_images](ecrpublic/describe_images.zig), [describe_repositories](ecrpublic/describe_repositories.zig) |
| ecs | [create_cluster](ecs/create_cluster.zig), [delete_cluster](ecs/delete_cluster.zig), [describe_clusters](ecs/describe_clusters.zig), [describe_services](ecs/describe_services.zig), [list_clusters](ecs/list_clusters.zig), [list_services](ecs/list_services.zig), [list_tags_for_resource](ecs/list_tags_for_resource.zig), [list_tasks](ecs/list_tasks.zig), [tag_resource](ecs/tag_resource.zig), [untag_resource](ecs/untag_resource.zig) |
| efs | [describe_access_points](efs/describe_access_points.zig), [describe_file_systems](efs/describe_file_systems.zig), [describe_mount_targets](efs/describe_mount_targets.zig) |
| eks | [describe_cluster](eks/describe_cluster.zig), [list_clusters](eks/list_clusters.zig), [list_nodegroups](eks/list_nodegroups.zig) |
| elasticache | [describe_cache_clusters](elasticache/describe_cache_clusters.zig), [describe_cache_parameter_groups](elasticache/describe_cache_parameter_groups.zig), [describe_cache_parameters](elasticache/describe_cache_parameters.zig), [describe_cache_subnet_groups](elasticache/describe_cache_subnet_groups.zig), [describe_replication_groups](elasticache/describe_replication_groups.zig) |
| elasticbeanstalk | [describe_application_versions](elasticbeanstalk/describe_application_versions.zig), [describe_applications](elasticbeanstalk/describe_applications.zig), [describe_environments](elasticbeanstalk/describe_environments.zig), [list_available_solution_stacks](elasticbeanstalk/list_available_solution_stacks.zig) |
| elbv2 | [describe_listeners](elbv2/describe_listeners.zig), [describe_load_balancers](elbv2/describe_load_balancers.zig), [describe_target_groups](elbv2/describe_target_groups.zig), [describe_target_health](elbv2/describe_target_health.zig) |
| emr | [create_security_configuration](emr/create_security_configuration.zig), [delete_security_configuration](emr/delete_security_configuration.zig), [describe_security_configuration](emr/describe_security_configuration.zig), [list_security_configurations](emr/list_security_configurations.zig) |
| eventbridge | [create_event_bus](eventbridge/create_event_bus.zig), [delete_event_bus](eventbridge/delete_event_bus.zig), [delete_rule](eventbridge/delete_rule.zig), [describe_event_bus](eventbridge/describe_event_bus.zig), [describe_rule](eventbridge/describe_rule.zig), [list_event_buses](eventbridge/list_event_buses.zig), [list_rule_names_by_target](eventbridge/list_rule_names_by_target.zig), [list_rules](eventbridge/list_rules.zig), [list_targets_by_rule](eventbridge/list_targets_by_rule.zig), [put_events](eventbridge/put_events.zig), [put_rule](eventbridge/put_rule.zig) |
| firehose | [create_delivery_stream](firehose/create_delivery_stream.zig), [delete_delivery_stream](firehose/delete_delivery_stream.zig), [describe_delivery_stream](firehose/describe_delivery_stream.zig), [list_delivery_streams](firehose/list_delivery_streams.zig), [list_tags_for_delivery_stream](firehose/list_tags_for_delivery_stream.zig), [put_record](firehose/put_record.zig), [put_record_batch](firehose/put_record_batch.zig), [tag_delivery_stream](firehose/tag_delivery_stream.zig), [untag_delivery_stream](firehose/untag_delivery_stream.zig) |
| fsx | [create_file_system](fsx/create_file_system.zig), [delete_file_system](fsx/delete_file_system.zig), [describe_file_systems](fsx/describe_file_systems.zig) |
| globalaccelerator | [create_accelerator](globalaccelerator/create_accelerator.zig), [delete_accelerator](globalaccelerator/delete_accelerator.zig), [describe_accelerator](globalaccelerator/describe_accelerator.zig), [list_accelerators](globalaccelerator/list_accelerators.zig) |
| glue | [create_database](glue/create_database.zig), [delete_database](glue/delete_database.zig), [get_database](glue/get_database.zig), [get_databases](glue/get_databases.zig), [get_partitions](glue/get_partitions.zig), [get_table](glue/get_table.zig), [get_table_version](glue/get_table_version.zig), [get_table_versions](glue/get_table_versions.zig), [get_tables](glue/get_tables.zig) |
| guardduty | [get_detector](guardduty/get_detector.zig), [list_detectors](guardduty/list_detectors.zig) |
| iam | [elasti_cache](iam/elasti_cache.zig), [elasti_cache_serverless](iam/elasti_cache_serverless.zig), [rds](iam/rds.zig) |
| identitystore | [create_group](identitystore/create_group.zig), [delete_group](identitystore/delete_group.zig), [describe_group](identitystore/describe_group.zig), [list_groups](identitystore/list_groups.zig) |
| iot | [describe_thing](iot/describe_thing.zig), [list_thing_principals](iot/list_thing_principals.zig), [list_things](iot/list_things.zig) |
| kafka | [describe_configuration](kafka/describe_configuration.zig), [describe_configuration_revision](kafka/describe_configuration_revision.zig), [list_configuration_revisions](kafka/list_configuration_revisions.zig), [list_configurations](kafka/list_configurations.zig), [list_kafka_versions](kafka/list_kafka_versions.zig) |
| kinesis | [add_tags_to_stream](kinesis/add_tags_to_stream.zig), [create_stream](kinesis/create_stream.zig), [delete_stream](kinesis/delete_stream.zig), [deregister_stream_consumer](kinesis/deregister_stream_consumer.zig), [describe_stream](kinesis/describe_stream.zig), [describe_stream_consumer](kinesis/describe_stream_consumer.zig), [describe_stream_page](kinesis/describe_stream_page.zig), [describe_stream_summary](kinesis/describe_stream_summary.zig), [get_records](kinesis/get_records.zig), [get_shard_iterator](kinesis/get_shard_iterator.zig), [list_shards](kinesis/list_shards.zig), [list_stream_consumers](kinesis/list_stream_consumers.zig), [list_streams](kinesis/list_streams.zig), [list_tags_for_stream](kinesis/list_tags_for_stream.zig), [put_record](kinesis/put_record.zig), [put_records](kinesis/put_records.zig), [register_stream_consumer](kinesis/register_stream_consumer.zig), [remove_tags_from_stream](kinesis/remove_tags_from_stream.zig) |
| kinesisvideo | [describe_stream](kinesisvideo/describe_stream.zig), [get_data_endpoint](kinesisvideo/get_data_endpoint.zig), [list_streams](kinesisvideo/list_streams.zig), [list_tags_for_stream](kinesisvideo/list_tags_for_stream.zig), [tag_stream](kinesisvideo/tag_stream.zig), [untag_stream](kinesisvideo/untag_stream.zig) |
| kms | [decrypt](kms/decrypt.zig), [describe_key](kms/describe_key.zig), [encrypt](kms/encrypt.zig), [get_key_rotation_status](kms/get_key_rotation_status.zig), [list_aliases](kms/list_aliases.zig), [list_keys](kms/list_keys.zig), [list_keys_pages](kms/list_keys_pages.zig), [list_resource_tags](kms/list_resource_tags.zig), [tag_resource](kms/tag_resource.zig), [untag_resource](kms/untag_resource.zig) |
| lambda | [get_alias](lambda/get_alias.zig), [get_event_source_mapping](lambda/get_event_source_mapping.zig), [get_function_configuration](lambda/get_function_configuration.zig), [invoke](lambda/invoke.zig), [list_aliases](lambda/list_aliases.zig), [list_event_source_mappings](lambda/list_event_source_mappings.zig), [list_functions](lambda/list_functions.zig), [list_tags](lambda/list_tags.zig), [list_versions_by_function](lambda/list_versions_by_function.zig), [tag_resource](lambda/tag_resource.zig), [untag_resource](lambda/untag_resource.zig) |
| macie2 | [get_automated_discovery_configuration](macie2/get_automated_discovery_configuration.zig), [get_macie_session](macie2/get_macie_session.zig) |
| networkfirewall | [create_firewall_policy](networkfirewall/create_firewall_policy.zig), [delete_firewall_policy](networkfirewall/delete_firewall_policy.zig), [describe_firewall_policy](networkfirewall/describe_firewall_policy.zig), [list_firewall_policies](networkfirewall/list_firewall_policies.zig) |
| opensearch | [describe_domain](opensearch/describe_domain.zig), [list_domain_names](opensearch/list_domain_names.zig), [list_versions](opensearch/list_versions.zig) |
| organizations | [describe_organization](organizations/describe_organization.zig) |
| personalize | [create_dataset_group](personalize/create_dataset_group.zig), [delete_dataset_group](personalize/delete_dataset_group.zig), [describe_dataset_group](personalize/describe_dataset_group.zig), [list_dataset_groups](personalize/list_dataset_groups.zig) |
| polly | [describe_voices](polly/describe_voices.zig), [list_lexicons](polly/list_lexicons.zig) |
| pricing | [describe_services](pricing/describe_services.zig), [get_attribute_values](pricing/get_attribute_values.zig), [get_products](pricing/get_products.zig) |
| rds | [describe_db_clusters](rds/describe_db_clusters.zig), [describe_db_engine_versions](rds/describe_db_engine_versions.zig), [describe_db_instances](rds/describe_db_instances.zig), [describe_db_parameter_groups](rds/describe_db_parameter_groups.zig), [describe_db_parameters](rds/describe_db_parameters.zig), [describe_db_snapshots](rds/describe_db_snapshots.zig), [describe_db_subnet_groups](rds/describe_db_subnet_groups.zig) |
| redshift | [describe_cluster_parameter_groups](redshift/describe_cluster_parameter_groups.zig), [describe_cluster_subnet_groups](redshift/describe_cluster_subnet_groups.zig), [describe_clusters](redshift/describe_clusters.zig) |
| redshiftdata | [describe_statement](redshiftdata/describe_statement.zig), [execute_statement](redshiftdata/execute_statement.zig), [get_statement_result](redshiftdata/get_statement_result.zig), [list_statements](redshiftdata/list_statements.zig) |
| redshiftserverless | [create_namespace](redshiftserverless/create_namespace.zig), [create_workgroup](redshiftserverless/create_workgroup.zig), [delete_namespace](redshiftserverless/delete_namespace.zig), [delete_workgroup](redshiftserverless/delete_workgroup.zig), [get_namespace](redshiftserverless/get_namespace.zig), [get_workgroup](redshiftserverless/get_workgroup.zig), [list_namespaces](redshiftserverless/list_namespaces.zig), [list_workgroups](redshiftserverless/list_workgroups.zig) |
| rekognition | [create_collection](rekognition/create_collection.zig), [delete_collection](rekognition/delete_collection.zig), [describe_collection](rekognition/describe_collection.zig), [list_collections](rekognition/list_collections.zig) |
| resourceexplorer2 | [get_index](resourceexplorer2/get_index.zig), [list_indexes](resourceexplorer2/list_indexes.zig), [list_views](resourceexplorer2/list_views.zig) |
| resourcegroups | [get_group](resourcegroups/get_group.zig), [list_group_resources](resourcegroups/list_group_resources.zig), [list_groups](resourcegroups/list_groups.zig) |
| route53 | [get_hosted_zone](route53/get_hosted_zone.zig), [list_hosted_zones](route53/list_hosted_zones.zig), [list_resource_record_sets](route53/list_resource_record_sets.zig), [list_tags_for_resource](route53/list_tags_for_resource.zig) |
| route53resolver | [create_resolver_rule](route53resolver/create_resolver_rule.zig), [delete_resolver_rule](route53resolver/delete_resolver_rule.zig), [get_resolver_rule](route53resolver/get_resolver_rule.zig), [list_resolver_rules](route53resolver/list_resolver_rules.zig) |
| s3 | [delete_object](s3/delete_object.zig), [download_file](s3/download_file.zig), [file_roundtrip](s3/file_roundtrip.zig), [get_bucket_location](s3/get_bucket_location.zig), [get_bucket_tagging](s3/get_bucket_tagging.zig), [get_bucket_versioning](s3/get_bucket_versioning.zig), [get_object](s3/get_object.zig), [get_object_tagging](s3/get_object_tagging.zig), [get_object_to_writer](s3/get_object_to_writer.zig), [head_object](s3/head_object.zig), [list_buckets](s3/list_buckets.zig), [list_objects_v2](s3/list_objects_v2.zig), [multipart_upload](s3/multipart_upload.zig), [presign_download](s3/presign_download.zig), [presign_upload](s3/presign_upload.zig), [put_bytes](s3/put_bytes.zig), [put_object](s3/put_object.zig), [upload_file](s3/upload_file.zig) |
| sagemaker | [create_model](sagemaker/create_model.zig), [delete_model](sagemaker/delete_model.zig), [describe_model](sagemaker/describe_model.zig), [list_models](sagemaker/list_models.zig) |
| savingsplans | [describe_savings_plans](savingsplans/describe_savings_plans.zig), [describe_savings_plans_offerings](savingsplans/describe_savings_plans_offerings.zig) |
| scheduler | [get_schedule](scheduler/get_schedule.zig), [get_schedule_group](scheduler/get_schedule_group.zig), [list_schedule_groups](scheduler/list_schedule_groups.zig), [list_schedules](scheduler/list_schedules.zig) |
| schemas | [describe_registry](schemas/describe_registry.zig), [describe_schema](schemas/describe_schema.zig), [list_registries](schemas/list_registries.zig), [list_schema_versions](schemas/list_schema_versions.zig), [list_schemas](schemas/list_schemas.zig) |
| secretsmanager | [describe_secret](secretsmanager/describe_secret.zig), [get_secret_value](secretsmanager/get_secret_value.zig), [list_secret_version_ids](secretsmanager/list_secret_version_ids.zig), [list_secrets](secretsmanager/list_secrets.zig), [tag_resource](secretsmanager/tag_resource.zig), [untag_resource](secretsmanager/untag_resource.zig) |
| securityhub | [describe_hub](securityhub/describe_hub.zig), [describe_standards](securityhub/describe_standards.zig), [get_enabled_standards](securityhub/get_enabled_standards.zig) |
| servicecatalog | [create_portfolio](servicecatalog/create_portfolio.zig), [delete_portfolio](servicecatalog/delete_portfolio.zig), [describe_portfolio](servicecatalog/describe_portfolio.zig), [list_portfolios](servicecatalog/list_portfolios.zig) |
| servicequotas | [get_aws_default_service_quota](servicequotas/get_aws_default_service_quota.zig), [get_service_quota](servicequotas/get_service_quota.zig), [list_aws_default_service_quotas](servicequotas/list_aws_default_service_quotas.zig), [list_service_quotas](servicequotas/list_service_quotas.zig), [list_services](servicequotas/list_services.zig) |
| ses | [create_template](ses/create_template.zig), [delete_template](ses/delete_template.zig), [get_identity_verification_attributes](ses/get_identity_verification_attributes.zig), [get_send_quota](ses/get_send_quota.zig), [get_template](ses/get_template.zig), [list_identities](ses/list_identities.zig), [list_templates](ses/list_templates.zig) |
| sigv4 | [sign](sigv4/sign.zig) |
| sns | [create_topic](sns/create_topic.zig), [delete_topic](sns/delete_topic.zig), [get_subscription_attributes](sns/get_subscription_attributes.zig), [get_topic_attributes](sns/get_topic_attributes.zig), [list_subscriptions_by_topic](sns/list_subscriptions_by_topic.zig), [list_topics](sns/list_topics.zig), [list_topics_pages](sns/list_topics_pages.zig), [publish](sns/publish.zig), [subscribe](sns/subscribe.zig), [unsubscribe](sns/unsubscribe.zig) |
| sqs | [change_message_visibility](sqs/change_message_visibility.zig), [create_fifo_queue](sqs/create_fifo_queue.zig), [create_queue](sqs/create_queue.zig), [delete_message](sqs/delete_message.zig), [delete_message_batch](sqs/delete_message_batch.zig), [delete_queue](sqs/delete_queue.zig), [get_queue_attributes](sqs/get_queue_attributes.zig), [get_queue_url](sqs/get_queue_url.zig), [list_dead_letter_source_queues](sqs/list_dead_letter_source_queues.zig), [list_queue_tags](sqs/list_queue_tags.zig), [list_queues](sqs/list_queues.zig), [receive_message](sqs/receive_message.zig), [send_message](sqs/send_message.zig), [send_message_batch](sqs/send_message_batch.zig), [tag_queue](sqs/tag_queue.zig), [untag_queue](sqs/untag_queue.zig), [worker](sqs/worker.zig) |
| ssm | [delete_parameter](ssm/delete_parameter.zig), [describe_parameters](ssm/describe_parameters.zig), [describe_parameters_pages](ssm/describe_parameters_pages.zig), [get_parameter](ssm/get_parameter.zig), [get_parameter_history](ssm/get_parameter_history.zig), [get_parameters](ssm/get_parameters.zig), [get_parameters_by_path](ssm/get_parameters_by_path.zig), [list_parameter_tags](ssm/list_parameter_tags.zig), [put_parameter](ssm/put_parameter.zig) |
| ssoadmin | [create_permission_set](ssoadmin/create_permission_set.zig), [delete_permission_set](ssoadmin/delete_permission_set.zig), [describe_permission_set](ssoadmin/describe_permission_set.zig), [list_instances](ssoadmin/list_instances.zig), [list_permission_sets](ssoadmin/list_permission_sets.zig) |
| stepfunctions | [create_state_machine](stepfunctions/create_state_machine.zig), [delete_state_machine](stepfunctions/delete_state_machine.zig), [describe_execution](stepfunctions/describe_execution.zig), [describe_state_machine](stepfunctions/describe_state_machine.zig), [get_execution_history](stepfunctions/get_execution_history.zig), [list_executions](stepfunctions/list_executions.zig), [list_state_machines](stepfunctions/list_state_machines.zig), [start_execution](stepfunctions/start_execution.zig) |
| sts | [assume_role](sts/assume_role.zig), [error_details](sts/error_details.zig), [get_caller_identity](sts/get_caller_identity.zig) |
| tagging | [get_resources](tagging/get_resources.zig), [get_tag_keys](tagging/get_tag_keys.zig), [get_tag_values](tagging/get_tag_values.zig) |
| textract | [create_adapter](textract/create_adapter.zig), [delete_adapter](textract/delete_adapter.zig), [get_adapter](textract/get_adapter.zig), [list_adapters](textract/list_adapters.zig), [update_adapter](textract/update_adapter.zig) |
| transcribe | [create_vocabulary](transcribe/create_vocabulary.zig), [delete_vocabulary](transcribe/delete_vocabulary.zig), [get_vocabulary](transcribe/get_vocabulary.zig), [list_vocabularies](transcribe/list_vocabularies.zig) |
| transfer | [create_server](transfer/create_server.zig), [delete_server](transfer/delete_server.zig), [describe_server](transfer/describe_server.zig), [list_servers](transfer/list_servers.zig) |
| translate | [list_languages](translate/list_languages.zig), [list_terminologies](translate/list_terminologies.zig), [translate_text](translate/translate_text.zig) |
| typed | [dynamodb](typed/dynamodb.zig), [sqs](typed/sqs.zig) |
| wafv2 | [create_ip_set](wafv2/create_ip_set.zig), [delete_ip_set](wafv2/delete_ip_set.zig), [get_ip_set](wafv2/get_ip_set.zig), [list_ip_sets](wafv2/list_ip_sets.zig), [update_ip_set](wafv2/update_ip_set.zig) |
| workspaces | [create_ip_group](workspaces/create_ip_group.zig), [delete_ip_group](workspaces/delete_ip_group.zig), [describe_ip_groups](workspaces/describe_ip_groups.zig), [update_rules_of_ip_group](workspaces/update_rules_of_ip_group.zig) |
| xray | [get_group](xray/get_group.zig), [get_groups](xray/get_groups.zig), [get_sampling_rules](xray/get_sampling_rules.zig) |
