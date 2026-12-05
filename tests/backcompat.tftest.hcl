# Retrocompatibilidad: configuraciones que NO usan los campos nuevos (timeouts).
# Las aserciones solo usan valores que ya produce la v2.1.1 (claves de for_each,
# nombres físicos, key_schema y atributos), por lo que este archivo pasa igual en esa versión.
# Sin credenciales ni acceso a AWS: terraform init -backend=false && terraform test

mock_provider "aws" {
  alias = "project"
}

variables {
  client      = "acme"
  project     = "demo"
  environment = "dev"
  application = "app"

  dynamo_config = {
    # hash + range, GSI (hash / hash+range / INCLUDE), LSI, stream, TTL, PITR, SSE con KMS
    orders = {
      billing_mode           = "PAY_PER_REQUEST"
      hash_key               = "order_id"
      range_key              = "created_at"
      point_in_time_recovery = true
      functionality          = "orders"

      attributes = [
        { name = "order_id", type = "S" },
        { name = "created_at", type = "S" },
        { name = "customer_id", type = "S" },
        { name = "status", type = "S" },
        { name = "priority", type = "N" },
      ]

      server_side_encryption = {
        enabled     = true
        kms_key_arn = "arn:aws:kms:us-east-1:123456789012:key/12345678-1234-1234-1234-123456789012"
      }

      stream_enabled     = true
      stream_view_type   = "NEW_AND_OLD_IMAGES"
      ttl_enabled        = true
      ttl_attribute_name = "expires_at"

      global_secondary_indexes = [
        {
          name            = "gsi-by-customer"
          key_schema      = [{ attribute_name = "customer_id", key_type = "HASH" }]
          projection_type = "ALL"
        },
        {
          name = "gsi-by-status"
          key_schema = [
            { attribute_name = "status", key_type = "HASH" },
            { attribute_name = "created_at", key_type = "RANGE" },
          ]
          projection_type    = "INCLUDE"
          non_key_attributes = ["customer_id"]
        },
        {
          name = "gsi-by-priority"
          key_schema = [
            { attribute_name = "status", key_type = "HASH" },
            { attribute_name = "priority", key_type = "RANGE" },
          ]
          projection_type = "KEYS_ONLY"
        },
      ]

      local_secondary_indexes = [
        {
          name            = "lsi-by-status"
          range_key       = "status"
          projection_type = "ALL"
        },
      ]
    }

    # PROVISIONED con autoscaling de tabla y de GSI
    sessions = {
      billing_mode                = "PROVISIONED"
      read_capacity               = 5
      write_capacity              = 5
      hash_key                    = "session_id"
      point_in_time_recovery      = false
      deletion_protection_enabled = false
      functionality               = "sessions"

      attributes = [
        { name = "session_id", type = "S" },
        { name = "user_id", type = "S" },
      ]

      server_side_encryption = { enabled = true }

      global_secondary_indexes = [
        {
          name            = "gsi-by-user"
          key_schema      = [{ attribute_name = "user_id", key_type = "HASH" }]
          projection_type = "ALL"
          read_capacity   = 2
          write_capacity  = 2
          autoscaling_read = {
            min_capacity = 2
            max_capacity = 10
          }
          autoscaling_write = {
            min_capacity = 2
            max_capacity = 10
          }
        },
      ]

      autoscaling_enabled = true
      autoscaling_read = {
        min_capacity = 5
        max_capacity = 50
      }
      autoscaling_write = {
        min_capacity = 5
        max_capacity = 50
      }
    }

    # Mínima: solo hash, sin extras
    plain = {
      billing_mode  = "PAY_PER_REQUEST"
      hash_key      = "id"
      functionality = "plain"
      attributes    = [{ name = "id", type = "S" }]

      server_side_encryption = { enabled = true }
    }
  }
}

run "claves_y_nombres" {
  command = plan

  providers = { aws.project = aws.project }

  assert {
    condition     = toset(keys(aws_dynamodb_table.dynamo_table)) == toset(["orders", "plain", "sessions"])
    error_message = "Las claves de for_each de la tabla cambiaron."
  }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["orders"].name == "acme-demo-dev-ddb-app-orders"
    error_message = "Nombre físico de orders distinto."
  }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["sessions"].name == "acme-demo-dev-ddb-app-sessions"
    error_message = "Nombre físico de sessions distinto."
  }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["plain"].name == "acme-demo-dev-ddb-app-plain"
    error_message = "Nombre físico de plain distinto."
  }

  assert {
    condition     = output.table_names == { orders = "acme-demo-dev-ddb-app-orders", plain = "acme-demo-dev-ddb-app-plain", sessions = "acme-demo-dev-ddb-app-sessions" }
    error_message = "Output table_names distinto."
  }
}

run "claves_de_tabla_y_atributos_base" {
  command = plan

  providers = { aws.project = aws.project }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["orders"].hash_key == "order_id" && aws_dynamodb_table.dynamo_table["orders"].range_key == "created_at"
    error_message = "hash/range de orders distintos."
  }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["plain"].hash_key == "id" && aws_dynamodb_table.dynamo_table["plain"].range_key == null
    error_message = "hash/range de plain distintos."
  }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["orders"].billing_mode == "PAY_PER_REQUEST" && aws_dynamodb_table.dynamo_table["sessions"].billing_mode == "PROVISIONED"
    error_message = "billing_mode distinto."
  }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["sessions"].read_capacity == 5 && aws_dynamodb_table.dynamo_table["sessions"].write_capacity == 5
    error_message = "Capacidad provisionada distinta."
  }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["orders"].deletion_protection_enabled == true && aws_dynamodb_table.dynamo_table["sessions"].deletion_protection_enabled == false
    error_message = "deletion_protection_enabled distinto (default true)."
  }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["orders"].point_in_time_recovery[0].enabled == true && aws_dynamodb_table.dynamo_table["sessions"].point_in_time_recovery[0].enabled == false
    error_message = "PITR distinto."
  }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["orders"].server_side_encryption[0].enabled == true && aws_dynamodb_table.dynamo_table["orders"].server_side_encryption[0].kms_key_arn == "arn:aws:kms:us-east-1:123456789012:key/12345678-1234-1234-1234-123456789012"
    error_message = "SSE con KMS distinto."
  }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["orders"].stream_enabled == true && aws_dynamodb_table.dynamo_table["orders"].stream_view_type == "NEW_AND_OLD_IMAGES"
    error_message = "Stream de orders distinto."
  }

  assert {
    condition     = aws_dynamodb_table.dynamo_table["plain"].stream_enabled == false
    error_message = "Stream de plain distinto."
  }

  assert {
    condition     = length(aws_dynamodb_table.dynamo_table["orders"].ttl) == 1 && aws_dynamodb_table.dynamo_table["orders"].ttl[0].attribute_name == "expires_at" && aws_dynamodb_table.dynamo_table["orders"].ttl[0].enabled == true
    error_message = "TTL de orders distinto."
  }

  assert {
    condition     = length(aws_dynamodb_table.dynamo_table["plain"].ttl) == 0
    error_message = "plain no debería tener bloque ttl."
  }

  assert {
    condition     = length(aws_dynamodb_table.dynamo_table["orders"].attribute) == 5
    error_message = "Cantidad de attribute distinta."
  }

  # Sin lo nuevo: no hay bloque timeouts
  assert {
    condition     = aws_dynamodb_table.dynamo_table["orders"].timeouts == null && aws_dynamodb_table.dynamo_table["sessions"].timeouts == null && aws_dynamodb_table.dynamo_table["plain"].timeouts == null
    error_message = "Sin configurar timeouts no debe haber bloque timeouts."
  }
}

run "indices_y_key_schema_en_orden" {
  command = plan

  providers = { aws.project = aws.project }

  assert {
    condition     = toset([for g in aws_dynamodb_table.dynamo_table["orders"].global_secondary_index : g.name]) == toset(["gsi-by-customer", "gsi-by-priority", "gsi-by-status"])
    error_message = "Nombres de GSI distintos."
  }

  assert {
    condition     = [for g in aws_dynamodb_table.dynamo_table["orders"].global_secondary_index : [for ks in g.key_schema : "${ks.attribute_name}:${ks.key_type}"] if g.name == "gsi-by-customer"][0] == ["customer_id:HASH"]
    error_message = "key_schema de gsi-by-customer distinto."
  }

  assert {
    condition     = [for g in aws_dynamodb_table.dynamo_table["orders"].global_secondary_index : [for ks in g.key_schema : "${ks.attribute_name}:${ks.key_type}"] if g.name == "gsi-by-status"][0] == ["status:HASH", "created_at:RANGE"]
    error_message = "key_schema de gsi-by-status distinto (o en otro orden)."
  }

  assert {
    condition     = [for g in aws_dynamodb_table.dynamo_table["orders"].global_secondary_index : [for ks in g.key_schema : "${ks.attribute_name}:${ks.key_type}"] if g.name == "gsi-by-priority"][0] == ["status:HASH", "priority:RANGE"]
    error_message = "key_schema de gsi-by-priority distinto (o en otro orden)."
  }

  assert {
    condition     = [for g in aws_dynamodb_table.dynamo_table["orders"].global_secondary_index : g.projection_type if g.name == "gsi-by-status"][0] == "INCLUDE" && [for g in aws_dynamodb_table.dynamo_table["orders"].global_secondary_index : toset(g.non_key_attributes) if g.name == "gsi-by-status"][0] == toset(["customer_id"])
    error_message = "Proyección INCLUDE distinta."
  }

  assert {
    condition     = [for g in aws_dynamodb_table.dynamo_table["sessions"].global_secondary_index : g.read_capacity if g.name == "gsi-by-user"][0] == 2
    error_message = "Capacidad de GSI PROVISIONED distinta."
  }

  assert {
    condition     = length(aws_dynamodb_table.dynamo_table["orders"].local_secondary_index) == 1 && one(aws_dynamodb_table.dynamo_table["orders"].local_secondary_index).name == "lsi-by-status" && one(aws_dynamodb_table.dynamo_table["orders"].local_secondary_index).range_key == "status"
    error_message = "LSI distinto."
  }
}

run "autoscaling_mismas_claves" {
  command = plan

  providers = { aws.project = aws.project }

  assert {
    condition     = toset(keys(aws_appautoscaling_target.dynamodb_table_read)) == toset(["sessions"]) && toset(keys(aws_appautoscaling_target.dynamodb_table_write)) == toset(["sessions"])
    error_message = "Claves de autoscaling de tabla distintas."
  }

  assert {
    condition     = toset(keys(aws_appautoscaling_policy.dynamodb_table_read_policy)) == toset(["sessions"]) && toset(keys(aws_appautoscaling_policy.dynamodb_table_write_policy)) == toset(["sessions"])
    error_message = "Claves de políticas de autoscaling de tabla distintas."
  }

  assert {
    condition     = aws_appautoscaling_policy.dynamodb_table_read_policy["sessions"].name == "acme-demo-dev-ddb-app-sessions-read-scaling-policy" && aws_appautoscaling_policy.dynamodb_table_write_policy["sessions"].name == "acme-demo-dev-ddb-app-sessions-write-scaling-policy"
    error_message = "Nombres de políticas de autoscaling de tabla distintos."
  }

  assert {
    condition     = toset(keys(aws_appautoscaling_target.gsi_read)) == toset(["sessions-gsi-by-user"]) && toset(keys(aws_appautoscaling_target.gsi_write)) == toset(["sessions-gsi-by-user"])
    error_message = "Claves de autoscaling de GSI distintas."
  }

  assert {
    condition     = aws_appautoscaling_policy.gsi_read_policy["sessions-gsi-by-user"].name == "acme-demo-dev-ddb-app-sessions-gsi-by-user-read-scaling-policy"
    error_message = "Nombre de política de autoscaling de GSI distinto."
  }

  assert {
    condition     = aws_appautoscaling_target.dynamodb_table_read["sessions"].resource_id == "table/acme-demo-dev-ddb-app-sessions" && aws_appautoscaling_target.gsi_read["sessions-gsi-by-user"].resource_id == "table/acme-demo-dev-ddb-app-sessions/index/gsi-by-user"
    error_message = "resource_id de autoscaling distinto."
  }
}
